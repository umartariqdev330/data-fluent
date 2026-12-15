import json
import logging
import re
from dataclasses import replace

from bson import ObjectId
from django.conf import settings
from rest_framework import status

from api import usage
from api.controllers.connections import services as connection_services
from api.controllers.connections.security import log_audit_event
from api.errors import AppError
from database.models import (
    Conversation,
    DatabaseType,
    Message,
    MessageRole,
    MessageStatus,
)

from . import llm
from .insights import rule_based_insights, stats_for_ai
from .query_validator import QueryValidationError, describe_query, validate_query
from .schema_context import render_schema

HISTORY_TURNS = 6

logger = logging.getLogger(__name__)


def get_user_conversation(user, conversation_id):
    if not ObjectId.is_valid(str(conversation_id)):
        raise AppError("Conversation not found.", status.HTTP_404_NOT_FOUND)
    conversation = Conversation.objects.filter(pk=ObjectId(str(conversation_id)), user=user).first()
    if conversation is None:
        raise AppError("Conversation not found.", status.HTTP_404_NOT_FOUND)
    return conversation


def get_user_message_with_result(user, message_id):
    """An assistant answer with results, owned by `user` (others' messages look missing)."""
    not_found = AppError("Result not found.", status.HTTP_404_NOT_FOUND)
    if not ObjectId.is_valid(str(message_id)):
        raise not_found
    message = Message.objects.filter(pk=ObjectId(str(message_id))).select_related("conversation").first()
    if message is None or message.conversation.user_id != user.pk or not message.result:
        raise not_found
    return message


def list_user_conversations(user):
    return Conversation.objects.filter(user=user)


def delete_conversation(conversation):
    conversation.delete()


def handle_message(user, connection_id, conversation_id, text, ai_insights=False, ip_address="", language="en"):
    """Full question -> query -> validation -> execution flow. Returns (conversation, user_msg, reply)."""
    connection = connection_services.get_user_connection(user, connection_id)
    conversation = _get_or_start_conversation(user, connection, conversation_id, text)
    history = build_llm_history(conversation)
    user_message = Message.objects.create(conversation=conversation, role=MessageRole.USER, content=text)

    with usage.track(user, "question") as event:
        try:
            reply = _answer(connection, conversation, text, history, ai_insights, language=language)
        except AppError as exc:
            reply = _reply(conversation, str(exc.detail), MessageStatus.ERROR)
        event.ok = reply.status != MessageStatus.ERROR

    conversation.save(update_fields=["updated_at"])
    return conversation, user_message, reply


def set_feedback(user, message_id, value, comment=""):
    """Rate an answer 👍 ("up") / 👎 ("down"), or clear the rating ("")."""
    message = _user_assistant_message(user, message_id)
    message.feedback = value
    message.feedback_comment = comment[:1000] if value else ""
    message.save(update_fields=["feedback", "feedback_comment"])
    return message


def answer_source(user, message_id, need="create"):
    """For reusing an answer (schedule, pin, alert): the message, its question and its database.

    The user must still have `need` access to the database the answer came from.
    """
    message = _user_assistant_message(user, message_id)
    conversation = message.conversation
    if not message.query or message.status != MessageStatus.OK or not conversation.connection_id:
        raise AppError("This answer has no query that can be reused.")
    connection = connection_services.get_user_connection(user, conversation.connection_id, need=need)
    question = (
        conversation.messages.filter(role=MessageRole.USER, created_at__lte=message.created_at)
        .order_by("-created_at")
        .first()
    )
    return message, question.content if question else "", connection


def _user_assistant_message(user, message_id):
    not_found = AppError("Answer not found.", status.HTTP_404_NOT_FOUND)
    if not ObjectId.is_valid(str(message_id)):
        raise not_found
    message = Message.objects.filter(pk=ObjectId(str(message_id))).select_related("conversation").first()
    if message is None or message.conversation.user_id != user.pk or message.role != MessageRole.ASSISTANT:
        raise not_found
    return message


def suggest_correction(error_msg, db_type, schema):
    lower_err = str(error_msg).lower()
    items_key = "collections" if db_type == DatabaseType.MONGODB else "tables"
    items = [t["name"] for t in schema.get(items_key, [])]
    if any(k in lower_err for k in ["unknown or disallowed table", "does not exist", "no such table"]):
        return f"Try querying one of the available {items_key}: {', '.join(items[:6])}."
    if any(k in lower_err for k in ["unknown column", "invalid field", "attributeerror"]):
        return "Check if the column name matches the schema, or ask to see the table schema."
    if "syntax" in lower_err or "parse" in lower_err:
        return f"Ensure query conforms to read-only {db_type} syntax."
    return "Consider refining your question with explicit table names or filtering criteria."


def _answer(connection, conversation, text, history, ai_insights, language="en"):
    """Plan, validate and run a query. A rejected or failing query gets one automatic retry,
    with the problem explained to the model (never any data)."""
    schema = connection_services.get_schema(connection)
    schema_text = render_schema(schema, text, connection.max_prompt_tables or 40)
    max_rows = settings.CHAT_MAX_ROWS
    config = replace(connection_services.build_config(connection), max_rows=max_rows)

    question, turns = text, history
    for attempt in range(1 + RETRIES):
        plan = llm.generate_query(question, schema_text, connection.db_type, turns, language=language)
        if plan["action"] == "clarify" or not plan["query"].strip():
            clarification = plan["clarification"] or "Could you rephrase the question with more detail?"
            return _reply(conversation, clarification, MessageStatus.CLARIFICATION)

        try:
            validated = validate_query(plan["query"], connection.db_type, schema, max_rows)
        except QueryValidationError as exc:
            failure = ("rejected", str(exc), plan["query"])
        else:
            try:
                result = connection_services.run_connector(config, "execute", validated)
                break
            except AppError as exc:
                failure = ("failed", str(exc.detail), describe_query(validated, connection.db_type))

        kind, problem, failed_query = failure
        log_audit_event(
            conversation.user,
            "query_validation_failed" if kind == "rejected" else "query_execution_failed",
            "query",
            connection.pk,
            status="rejected" if kind == "rejected" else "error",
            details={"db_type": connection.db_type, "error": problem, "attempt": attempt + 1},
        )
        if attempt < RETRIES:
            # Ask again with the problem explained. Quoted text is removed from database errors,
            # since an error can quote a value from the data.
            turns = history + [
                {"role": "user", "content": text},
                {"role": "assistant", "content": f"Query used:\n{failed_query}"},
            ]
            question = (
                f"That query was {kind}: {_without_quoted_values(problem)}\n"
                f"Write a corrected query for the original question: {text}"
            )
            continue
        return _reply(
            conversation,
            _friendly_failure(kind, problem, connection.db_type, schema),
            MessageStatus.ERROR,
            query=failed_query,
        )

    log_audit_event(
        conversation.user,
        "query_executed",
        "query",
        connection.pk,
        status="success",
        details={"row_count": result.get("row_count", 0), "db_type": connection.db_type},
    )

    summary = plan["explanation"] or "Here are the results."
    return _reply(
        conversation,
        summary,
        MessageStatus.OK,
        query=describe_query(validated, connection.db_type),
        result=_fit_for_storage(result),
        insights=insights_for(text, result, ai_insights, language),
    )


RETRIES = 1
QUOTED = re.compile(r"(['\"`]).*?\1")


def _without_quoted_values(message):
    return QUOTED.sub("'…'", message)[:300]


def _friendly_failure(kind, problem, db_type, schema):
    """A plain-language explanation first; the technical detail last, for whoever needs it."""
    suggestion = suggest_correction(problem, db_type, schema)
    if kind == "rejected":
        lead = "I couldn't write a safe query for that question."
    else:
        lead = "The database couldn't run the query I wrote for that question."
    return f"{lead} Try rephrasing it or naming the table you mean.\n\nDetails: {problem}\n\n💡 Suggestion: {suggestion}"


def _fit_for_storage(result):
    """Answers are stored in one MongoDB document (16 MB limit). Very wide or long results keep
    their first rows and are marked truncated, so saving never fails."""
    size = len(json.dumps(result, default=str))
    if size <= MAX_STORED_RESULT_BYTES or not result["rows"]:
        return result
    keep = max(1, int(len(result["rows"]) * MAX_STORED_RESULT_BYTES / size))
    return {**result, "rows": result["rows"][:keep], "row_count": keep, "truncated": True}


MAX_STORED_RESULT_BYTES = 8 * 1024 * 1024


def insights_for(question, result, ai_insights, language="en"):
    """AI insights from statistics only (when the user opted in), otherwise rule-based ones."""
    if ai_insights and result["rows"]:
        try:
            return llm.generate_insights(question, stats_for_ai(result), language)
        except AppError:
            logger.warning("AI insights unavailable; using rule-based insights")
    return rule_based_insights(result)


def _reply(conversation, content, status_value, query="", result=None, insights=None):
    return Message.objects.create(
        conversation=conversation,
        role=MessageRole.ASSISTANT,
        content=content,
        status=status_value,
        query=query,
        result=result,
        insights=insights,
    )


def _get_or_start_conversation(user, connection, conversation_id, text):
    if conversation_id:
        conversation = get_user_conversation(user, conversation_id)
        if conversation.connection_id != connection.pk:
            raise AppError("This conversation belongs to a different connection.")
        return conversation
    return Conversation.objects.create(
        user=user,
        connection=connection,
        connection_name=connection.name,
        db_type=connection.db_type,
        title=text[:80],
    )


def build_llm_history(conversation):
    """Earlier questions and generated queries only. Results and record values are excluded by design."""
    messages = list(conversation.messages.order_by("-created_at")[: HISTORY_TURNS * 2])[::-1]
    history = []
    for message in messages:
        if message.role == MessageRole.USER:
            history.append({"role": "user", "content": message.content})
        elif message.status == MessageStatus.CLARIFICATION:
            history.append({"role": "assistant", "content": message.content})
        elif message.query:
            parts = []
            if message.content:
                parts.append(message.content)
            parts.append(f"Query used:\n{message.query}")
            history.append({"role": "assistant", "content": "\n".join(parts)})
        else:
            history.append({"role": "assistant", "content": "(That request failed.)"})
    # The API expects alternating turns starting with the user.
    while history and history[0]["role"] != "user":
        history.pop(0)
    return _merge_consecutive(history)


def _merge_consecutive(history):
    merged = []
    for item in history:
        if merged and merged[-1]["role"] == item["role"]:
            merged[-1]["content"] += "\n" + item["content"]
        else:
            merged.append(dict(item))
    # The new question is appended as a user turn, so history must end with the assistant.
    if merged and merged[-1]["role"] == "user":
        merged.pop()
    return merged



