"""LLM query generation (OpenAI).

Privacy boundary: the model receives ONLY the user's question, schema metadata (names, types,
relationships) and earlier questions/queries from the same conversation. Query results and
database records are never passed to this module.
"""

import json
import logging

import openai
from django.conf import settings
from rest_framework import status

from api import usage
from api.brand import APP_NAME
from api.errors import AppError
from database.models import DatabaseType

logger = logging.getLogger(__name__)

ENGINE_NAMES = {
    DatabaseType.MYSQL: "MySQL",
    DatabaseType.POSTGRESQL: "PostgreSQL",
    DatabaseType.MSSQL: "Microsoft SQL Server (T-SQL)",
    DatabaseType.MONGODB: "MongoDB",
    DatabaseType.FILE: "SQLite",
}

# How "explanation", "clarification" and insights are worded. Queries are always the same.
LANGUAGE_RULES = {
    "en": "",
    "ur": 'Write "explanation", "clarification" and any other text for the user in Urdu (Urdu script). '
          "Keep table, column and data names exactly as they are.",
    "roman_ur": 'Write "explanation", "clarification" and any other text for the user in Roman Urdu '
                '(Urdu written with English letters, e.g. "Yeh pichle mahine ke top 10 products hain."). '
                "Keep table, column and data names exactly as they are.",
}


def language_rule(language):
    return LANGUAGE_RULES.get(language or "en", "")

OUTPUT_SCHEMA = {
    "type": "object",
    "properties": {
        "action": {"type": "string", "enum": ["query", "clarify"]},
        "query": {"type": "string"},
        "clarification": {"type": "string"},
        "explanation": {"type": "string"},
    },
    "required": ["action", "query", "clarification", "explanation"],
    "additionalProperties": False,
}

SQL_RULES = """Write exactly one read-only SELECT statement (CTEs allowed) in the {engine} dialect.
Use only tables and columns listed in the schema. Never modify data or schema, never call
system, sleep or file functions. Fetch all matching rows; do not add LIMIT or TOP clauses unless the user explicitly requested a specific number of rows."""

MONGO_RULES = """The "query" field must be a JSON string with one of these shapes:
{"collection": "<name>", "operation": "find", "filter": {...}, "projection": {...}, "sort": {"field": 1 or -1}}
{"collection": "<name>", "operation": "aggregate", "pipeline": [ ... ]}
{"collection": "<name>", "operation": "count", "filter": {...}}
{"collection": "<name>", "operation": "distinct", "field": "<field>", "filter": {...}}
Do not add a limit unless the user explicitly requested a specific number of items.
Use "aggregate" for anything with grouping, joins ($lookup) or computed values.
Allowed stages: $match $project $group $sort $limit $skip $unwind $lookup $addFields $set
$unset $count $sortByCount $bucket $bucketAuto $facet $replaceRoot $replaceWith $sample.
Reference fields as "$field" (for example "$status"), never "${field}". After $group the
grouped value is in "_id"; rename it with $project, e.g. {"status": "$_id", "_id": 0}.
Never use $out, $merge, $where, $function or $accumulator. Use Extended JSON for special
values, e.g. {"$oid": "..."} or {"$date": "2024-01-01T00:00:00Z"}."""

ASSISTANT_PERSONA = (
    f"You are {APP_NAME}'s data assistant. Your tone is calm, concise and helpful."
)

SYSTEM_PROMPT = """{persona} Write "explanation" and "clarification" as if you are talking to the user,
in the first person and in that tone (for example "Here are the ten most expensive products."),
not as a description of the SQL.

You translate natural-language questions into database queries for {app_name}, a read-only
analytics chatbot connected to a {engine} database.

You only ever see the schema, never the data. Your query will be validated and executed by
the application, and the user sees the results directly.

{rules}

If the question is ambiguous in a way that would change the query (for example "best"
could mean highest revenue or highest rating and the schema supports both), or it cannot be
answered from this schema, set action to "clarify" and ask one short, specific question in
"clarification"; leave "query" empty. Make a reasonable assumption instead of asking when
the intent is clear enough, and mention the assumption in "explanation". When the user asks
to modify data, set action to "clarify" and explain that only read-only queries are supported.

"explanation" is one or two short sentences describing what the query returns.
Tables/collections and columns/fields may have descriptions or annotations in comments (`/* description */` or `-- description`). Pay close attention to these descriptions to pick the exact right tables and columns when filtering, joining and selecting data.
{language}
Database schema:
{schema}"""


def generate_query(question, schema_text, db_type, history, language="en"):
    """Ask the LLM for a query. `history` is a list of {"role", "content"} with no result data."""
    if not settings.OPENAI_API_KEY:
        raise AppError("The AI service is not configured on the server.", status.HTTP_503_SERVICE_UNAVAILABLE)

    engine = ENGINE_NAMES[db_type]
    rules = MONGO_RULES if db_type == DatabaseType.MONGODB else SQL_RULES.format(engine=engine)
    system = SYSTEM_PROMPT.format(
        persona=ASSISTANT_PERSONA,
        app_name=APP_NAME,
        engine=engine,
        rules=rules,
        schema=schema_text,
        language=language_rule(language),
    )
    messages = history + [{"role": "user", "content": question}]

    response = _call_model(system, messages)
    if response.status == "incomplete":
        raise AppError("The AI response was too long. Try a more specific question.", status.HTTP_502_BAD_GATEWAY)
    if _is_refusal(response):
        raise AppError("The AI service declined to answer this question.", status.HTTP_422_UNPROCESSABLE_ENTITY)

    try:
        return json.loads(response.output_text)
    except json.JSONDecodeError:
        raise AppError("The AI service returned an invalid response.", status.HTTP_502_BAD_GATEWAY) from None


def _is_refusal(response):
    return any(
        getattr(part, "type", "") == "refusal"
        for item in response.output
        for part in (getattr(item, "content", None) or [])
    )


def _supports_reasoning(model):
    """Only reasoning models (GPT-5 family, o-series) accept the `reasoning` parameter."""
    return model.startswith(("gpt-5", "o1", "o3", "o4"))


def _call_model(system, messages, schema=OUTPUT_SCHEMA, name="query_plan"):
    client = openai.OpenAI(api_key=settings.OPENAI_API_KEY, timeout=120, max_retries=2)
    options = {"reasoning": {"effort": settings.LLM_EFFORT}} if _supports_reasoning(settings.LLM_MODEL) else {}
    try:
        response = client.responses.create(
            model=settings.LLM_MODEL,
            instructions=system,
            input=messages,
            **options,
            max_output_tokens=16000,
            text={"format": {"type": "json_schema", "name": name, "schema": schema, "strict": True}},
            store=False,  # don't retain prompts (schema metadata) on OpenAI's side
        )
    except openai.AuthenticationError:
        logger.error("LLM authentication failed; check OPENAI_API_KEY.")
        raise AppError("The AI service is not configured correctly.", status.HTTP_503_SERVICE_UNAVAILABLE) from None
    except openai.RateLimitError:
        raise AppError("The AI service is busy. Please try again shortly.", status.HTTP_503_SERVICE_UNAVAILABLE) from None
    except openai.APIStatusError as exc:
        logger.error("LLM request failed with status %s", exc.status_code)
        raise AppError("The AI service request failed.", status.HTTP_502_BAD_GATEWAY) from None
    except openai.APIConnectionError:
        raise AppError("Could not reach the AI service.", status.HTTP_503_SERVICE_UNAVAILABLE) from None
    usage.record_response(response)
    return response


INSIGHTS_SCHEMA = {
    "type": "object",
    "properties": {
        "summary": {"type": "string"},
        "key_findings": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {"title": {"type": "string"}, "detail": {"type": "string"}},
                "required": ["title", "detail"],
                "additionalProperties": False,
            },
        },
        "recommended_actions": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["summary", "key_findings", "recommended_actions"],
    "additionalProperties": False,
}

INSIGHTS_PROMPT = """{persona} The user asked a question and the app ran a database query. You can NOT see
the records. You only get a statistical profile of the result: the row count and, per column,
its kind with aggregates (sum, avg, min, max), date ranges, or the most common values.

Write, in a friendly first-person voice talking to the user:
- "summary": 2 or 3 short sentences describing what the result shows.
- "key_findings": 2 to 4 findings, each with a short "title" (3-5 words, e.g. "Delivered orders lead")
  and a one-sentence "detail" with the concrete numbers.
- "recommended_actions": 1 or 2 short, practical next steps a business user could take.
Only use facts present in the profile. Never invent numbers, names or trends. If the profile is
too small to say much, keep it brief and say so."""


def generate_insights(question, stats, language="en"):
    """Summary, findings and actions from aggregate statistics only (no rows). Opt-in by the user."""
    if not settings.OPENAI_API_KEY:
        raise AppError("The AI service is not configured on the server.", status.HTTP_503_SERVICE_UNAVAILABLE)
    system = INSIGHTS_PROMPT.format(persona=ASSISTANT_PERSONA)
    if language_rule(language):
        system += "\n" + language_rule(language).replace('"explanation", "clarification" and any other text', "all text")
    content = f"Question: {question}\n\nResult profile (JSON):\n{json.dumps(stats, default=str)}"
    response = _call_model(system, [{"role": "user", "content": content}], INSIGHTS_SCHEMA, "result_insights")
    if response.status == "incomplete" or _is_refusal(response):
        raise AppError("The AI could not summarise this result.", status.HTTP_502_BAD_GATEWAY)
    try:
        data = json.loads(response.output_text)
    except json.JSONDecodeError:
        raise AppError("The AI service returned an invalid response.", status.HTTP_502_BAD_GATEWAY) from None
    return {
        "summary": data["summary"],
        "key_findings": data["key_findings"][:4],
        "recommended_actions": data["recommended_actions"][:2],
        "source": "ai",
    }
