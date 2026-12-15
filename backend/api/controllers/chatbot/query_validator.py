"""Validation of LLM-generated queries. Nothing reaches a database without passing through here.

SQL: parsed with sqlglot for the target dialect; only a single read-only SELECT over known
tables is accepted, and the query that runs is re-generated from the validated syntax tree.
MongoDB: only `find` / `aggregate` over known collections with an allow-list of stages.
"""

import re

import sqlglot
from bson import json_util
from sqlglot import exp

from database.models import DatabaseType


class QueryValidationError(Exception):
    pass


WRITE_NODES = tuple(
    getattr(exp, name)
    for name in [
        "Insert", "Update", "Delete", "Merge", "Create", "Drop", "Alter", "Command", "Into",
        "Lock", "Transaction", "Commit", "Rollback", "Set", "Use", "Grant", "Revoke", "Copy",
        "TruncateTable", "Pragma", "LoadData", "Analyze", "Attach", "Detach",
    ]
    if hasattr(exp, name)
)

BLOCKED_FUNCTIONS = {
    "sleep", "pg_sleep", "pg_sleep_for", "pg_sleep_until", "benchmark", "waitfor",
    "load_file", "pg_read_file", "pg_read_binary_file", "pg_ls_dir", "pg_stat_file",
    "lo_import", "lo_export", "lo_get", "dblink", "dblink_exec", "xp_cmdshell", "openrowset",
    "opendatasource", "openquery", "pg_terminate_backend", "pg_cancel_backend", "set_config",
    "pg_reload_conf", "query_to_xml", "sys_exec", "sys_eval", "get_lock", "release_lock",
    # SQLite (uploaded files)
    "load_extension", "readfile", "writefile", "edit", "fts3_tokenizer", "zipfile", "sqlite_compileoption_get",
}

ALLOWED_MONGO_STAGES = {
    "$match", "$project", "$group", "$sort", "$limit", "$skip", "$unwind", "$lookup",
    "$addFields", "$set", "$unset", "$count", "$sortByCount", "$bucket", "$bucketAuto",
    "$facet", "$replaceRoot", "$replaceWith", "$sample", "$graphLookup",
}
BLOCKED_MONGO_OPERATORS = {
    "$where", "$function", "$accumulator", "$out", "$merge", "$unionWith", "$currentOp",
    "$listSessions", "$listLocalSessions", "$planCacheStats", "$collStats", "$indexStats",
    "$changeStream", "$documents", "$jsonSchema",
}
# A backslash before "$" that is not itself escaped (an even run of backslashes precedes it).
ESCAPED_DOLLAR = re.compile(r"(?<!\\)((?:\\\\)*)\\\$")


def validate_query(query, db_type, schema, max_rows=None):
    """Return the safe, executable form of `query` for this database, or raise QueryValidationError."""
    if not query or not query.strip():
        raise QueryValidationError("The generated query is empty.")
    if db_type == DatabaseType.MONGODB:
        collections = {c["name"] for c in schema.get("collections", [])}
        return validate_mongo_query(query, collections, max_rows)
    tables = {t["name"].lower() for t in schema.get("tables", [])}
    return validate_sql_query(query, schema["dialect"], tables, max_rows)


# --- SQL -----------------------------------------------------------------------------

def validate_sql_query(sql, dialect, allowed_tables, max_rows=None):
    try:
        statements = [s for s in sqlglot.parse(sql, read=dialect) if s is not None]
    except sqlglot.errors.SqlglotError:
        raise QueryValidationError("The generated SQL could not be parsed.") from None

    if len(statements) != 1:
        raise QueryValidationError("Only a single SQL statement is allowed.")
    tree = statements[0]
    if not isinstance(tree, exp.Query):
        raise QueryValidationError("Only SELECT queries are allowed.")

    for node in tree.walk():
        if isinstance(node, WRITE_NODES):
            raise QueryValidationError("The query contains a write or locking operation, which is not allowed.")
        if isinstance(node, exp.Func) and _function_name(node) in BLOCKED_FUNCTIONS:
            raise QueryValidationError(f"The function {_function_name(node)}() is not allowed.")

    _check_sql_tables(tree, allowed_tables)
    if max_rows is not None:
        return _apply_sql_limit(tree, max_rows).sql(dialect=dialect)
    return tree.sql(dialect=dialect)


def _function_name(node):
    name = node.name if isinstance(node, exp.Anonymous) else node.sql_name()
    return (name or "").lower()


def _check_sql_tables(tree, allowed_tables):
    cte_names = {cte.alias_or_name.lower() for cte in tree.find_all(exp.CTE)}
    for table in tree.find_all(exp.Table):
        if not isinstance(table.this, exp.Identifier):
            raise QueryValidationError("Table functions are not allowed.")
        if table.catalog:
            raise QueryValidationError("Cross-database queries are not allowed.")
        name = table.name.lower()
        qualified = f"{table.db}.{table.name}".lower() if table.db else name
        if qualified in allowed_tables or (not table.db and name in cte_names):
            continue
        raise QueryValidationError(f"Unknown or disallowed table: {qualified}.")


def _apply_sql_limit(tree, max_rows):
    """Cap the row count. One extra row lets the caller detect truncation."""
    if max_rows is None:
        return tree
    cap = max_rows + 1
    limit = tree.args.get("limit")
    current = _literal_int(limit.expression) if isinstance(limit, exp.Limit) else None
    if current is not None and current <= max_rows:
        return tree
    return tree.limit(cap)


def _literal_int(node):
    if isinstance(node, exp.Literal) and not node.is_string and node.this.isdigit():
        return int(node.this)
    return None


# --- MongoDB -------------------------------------------------------------------------

def validate_mongo_query(query, allowed_collections, max_rows=None):
    # "\$status" is not valid JSON (a common model slip); drop the stray backslash.
    query = ESCAPED_DOLLAR.sub(r"\1$", query)
    try:
        # json_util understands Extended JSON such as {"$oid": ...} and {"$date": ...}.
        spec = json_util.loads(query)
    except (ValueError, TypeError):
        raise QueryValidationError("The generated MongoDB query is not valid JSON.") from None
    if not isinstance(spec, dict):
        raise QueryValidationError("The MongoDB query must be a JSON object.")
    spec = _fix_field_paths(spec)

    collection = spec.get("collection")
    if collection not in allowed_collections:
        raise QueryValidationError(f"Unknown or disallowed collection: {collection}.")

    operation = spec.get("operation")
    if operation == "find":
        return _validate_find(spec, collection, max_rows)
    if operation == "aggregate":
        return _validate_aggregate(spec, collection, allowed_collections, max_rows)
    # Other read operations are rewritten as aggregation pipelines, so they pass the same checks.
    if operation in ("count", "countDocuments", "count_documents"):
        pipeline = [{"$match": _filter(spec)}, {"$count": "count"}]
        return _validate_aggregate({"pipeline": pipeline}, collection, allowed_collections, max_rows)
    if operation == "distinct":
        field = spec.get("field") or spec.get("key")
        if not isinstance(field, str) or not field or field.startswith("$"):
            raise QueryValidationError("A distinct query needs a 'field' name.")
        pipeline = [
            {"$match": _filter(spec)},
            {"$group": {"_id": f"${field}"}},
            {"$project": {"_id": 0, field: "$_id"}},
            {"$sort": {field: 1}},
        ]
        return _validate_aggregate({"pipeline": pipeline}, collection, allowed_collections, max_rows)
    raise QueryValidationError("Only read operations (find, aggregate, count, distinct) are allowed.")


def _filter(spec):
    filter_ = spec.get("filter") or spec.get("query") or {}
    if not isinstance(filter_, dict):
        raise QueryValidationError("The filter must be a JSON object.")
    return filter_


def _validate_find(spec, collection, max_rows=None):
    filter_, projection, sort = spec.get("filter") or {}, spec.get("projection") or {}, spec.get("sort") or {}
    for value in (filter_, projection, sort):
        if not isinstance(value, dict):
            raise QueryValidationError("filter, projection and sort must be JSON objects.")
        _check_operators(value)
    if any(v not in (1, -1) for v in sort.values()):
        raise QueryValidationError("Sort directions must be 1 or -1.")

    requested = spec.get("limit")
    if max_rows is not None:
        limit = requested if isinstance(requested, int) and 0 < requested <= max_rows else max_rows + 1
    else:
        limit = requested if isinstance(requested, int) and requested > 0 else 0
    return {"collection": collection, "operation": "find", "filter": filter_,
            "projection": projection, "sort": sort, "limit": limit}


def _validate_aggregate(spec, collection, allowed_collections, max_rows=None):
    pipeline = spec.get("pipeline")
    if not isinstance(pipeline, list):
        raise QueryValidationError("An aggregate query needs a 'pipeline' list.")
    _check_pipeline(pipeline, allowed_collections)
    final_pipeline = pipeline + [{"$limit": max_rows + 1}] if max_rows is not None else pipeline
    return {"collection": collection, "operation": "aggregate",
            "pipeline": final_pipeline}


def _check_pipeline(pipeline, allowed_collections):
    for stage in pipeline:
        if not isinstance(stage, dict) or len(stage) != 1:
            raise QueryValidationError("Each pipeline stage must be an object with exactly one operator.")
        name, body = next(iter(stage.items()))
        if name not in ALLOWED_MONGO_STAGES:
            raise QueryValidationError(f"The pipeline stage {name} is not allowed.")
        if name in ("$lookup", "$graphLookup"):
            if not isinstance(body, dict) or body.get("from") not in allowed_collections:
                raise QueryValidationError(f"{name} must reference a known collection.")
            if "pipeline" in body:
                _check_pipeline(body["pipeline"], allowed_collections)
        if name == "$facet":
            if not isinstance(body, dict):
                raise QueryValidationError("$facet must be an object of pipelines.")
            for sub_pipeline in body.values():
                if not isinstance(sub_pipeline, list):
                    raise QueryValidationError("$facet values must be pipelines.")
                _check_pipeline(sub_pipeline, allowed_collections)
        _check_operators(body)


def _check_operators(value):
    """Recursively reject dangerous operators anywhere in the query document."""
    if isinstance(value, dict):
        for key, item in value.items():
            if key in BLOCKED_MONGO_OPERATORS:
                raise QueryValidationError(f"The operator {key} is not allowed.")
            _check_operators(item)
    elif isinstance(value, list):
        for item in value:
            _check_operators(item)


def describe_query(validated, db_type):
    """Human-readable form of the executed query for the chat UI."""
    if db_type == DatabaseType.MONGODB:
        return json_util.dumps(validated, indent=2)
    return validated


TEMPLATE_FIELD = re.compile(r"^\$\{([A-Za-z_][\w.]*)\}$")


def _fix_field_paths(value):
    """Repair "${field}" (a common model slip) to MongoDB's "$field" field-path syntax."""
    if isinstance(value, dict):
        return {key: _fix_field_paths(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_fix_field_paths(item) for item in value]
    if isinstance(value, str):
        match = TEMPLATE_FIELD.match(value)
        return f"${match.group(1)}" if match else value
    return value
