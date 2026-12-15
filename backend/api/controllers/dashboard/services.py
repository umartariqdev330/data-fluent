import json
import logging
from datetime import timedelta

from bson import ObjectId
from django.core.cache import cache
from django.utils import timezone
from rest_framework import status

from api import usage
from api.controllers.chatbot import llm
from api.controllers.chatbot.insights import build_visuals
from api.controllers.chatbot.query_validator import QueryValidationError, describe_query, validate_query
from api.controllers.chatbot.schema_context import render_schema
from api.controllers.connections import services as connection_services
from api.errors import AppError
from database.models import (
    Conversation,
    DatabaseType,
    ExecutionStatus,
    PinnedChart,
    ReportExecution,
    UsageEvent,
    ScheduledReport,
)

logger = logging.getLogger(__name__)

NUMERIC_TYPES = {
    "int", "integer", "bigint", "smallint", "tinyint", "decimal", "numeric", "float",
    "double", "real", "money", "number", "double precision",
}
DATE_TYPES = {"date", "datetime", "timestamp", "timestamptz", "time", "year"}
CATEGORICAL_TYPES = {"varchar", "text", "char", "character varying", "nvarchar", "nchar", "string", "str"}


def get_dashboard_overview(user):
    """Aggregate live stats, schemas, and summary for the schema-based dashboard."""
    connections = list(connection_services.list_user_connections(user))

    connected_count = len(connections)
    verified_count = sum(1 for c in connections if c.last_test_ok is True)

    total_tables = 0
    total_columns = 0
    tables_summary = []

    for conn in connections:
        schema = _schema_or_none(conn)
        if schema is None:
            continue
        items = connection_services.schema_items(schema)
        row_counts = _row_counts(conn)
        total_tables += len(items)

        for item in items:
            t_stats = _analyze_table(conn, item, row_counts.get(item.get("name", "")))
            total_columns += t_stats["column_count"]
            tables_summary.append(t_stats)

    recent_conversations = Conversation.objects.filter(user=user).order_by("-updated_at")[:5]
    reports_count = ScheduledReport.objects.filter(user=user).count()
    week_ago = timezone.now() - timedelta(days=7)

    return {
        # Real activity numbers for the dashboard tiles.
        "questions_this_week": UsageEvent.objects.filter(user=user, kind="question", created_at__gte=week_ago).count(),
        "reports_run_this_week": ReportExecution.objects.filter(
            user=user, status=ExecutionStatus.COMPLETED, started_at__gte=week_ago
        ).count(),
        "pinned_count": PinnedChart.objects.filter(user=user).count(),
        "active_alerts": 0,
        "connections_count": connected_count,
        "verified_connections": verified_count,
        "total_tables": total_tables,
        "total_columns": total_columns,
        "tables": tables_summary[:50],  # top tables
        "candidate_metrics": [],
        "imported_schemas_count": 0,
        "saved_queries_count": 0,
        "scheduled_reports_count": reports_count,
        "recent_conversations": [
            {
                "_id": str(c.pk),
                "title": c.title,
                "connection_name": c.connection_name,
                "db_type": c.db_type,
                "updated_at": c.updated_at.isoformat(),
            }
            for c in recent_conversations
        ],
    }


FAILED_LOOKUP_SECONDS = 120
MAX_IMPORTED_SCHEMA_BYTES = 1_000_000


def _schema_or_none(connection):
    """The connection's schema, or None when it can't be read.

    A failure is remembered briefly so one unreachable database doesn't add a connect
    timeout to every dashboard load.
    """
    failed_key = f"dashboard_schema_failed:{connection.pk}:{connection.updated_at.timestamp()}"
    if cache.get(failed_key):
        return None
    try:
        return connection_services.get_schema(connection)
    except Exception as exc:
        logger.warning("Could not load schema for connection %s: %s", connection.name, exc)
        cache.set(failed_key, True, FAILED_LOOKUP_SECONDS)
        return None


def _row_counts(connection):
    """Estimated rows for every table of a connection in one catalog query ({} when unavailable)."""
    failed_key = f"dashboard_counts_failed:{connection.pk}:{connection.updated_at.timestamp()}"
    if cache.get(failed_key):
        return {}
    try:
        return connection_services.get_row_counts(connection)
    except Exception as exc:
        logger.warning("Could not estimate row counts for connection %s: %s", connection.name, exc)
        cache.set(failed_key, True, FAILED_LOOKUP_SECONDS)
        return {}


def _analyze_table(connection, item, row_count=None):
    """Categorize columns, detect keys, and infer potential business metrics."""
    table_name = item.get("name", "")
    columns = connection_services.item_columns(item)
    foreign_keys = item.get("foreign_keys", [])

    numeric_cols = []
    date_cols = []
    categorical_cols = []
    pks = []

    for col in columns:
        cname = col.get("name", "")
        ctype = str(col.get("type", "")).lower()
        if col.get("primary_key"):
            pks.append(cname)

        if any(nt in ctype for nt in NUMERIC_TYPES):
            numeric_cols.append(cname)
        elif any(dt in ctype for dt in DATE_TYPES):
            date_cols.append(cname)
        elif any(ct in ctype for ct in CATEGORICAL_TYPES):
            categorical_cols.append(cname)

    return {
        "connection_id": str(connection.pk),
        "connection_name": connection.name,
        "db_type": connection.db_type,
        "is_imported": False,
        "name": table_name,
        "column_count": len(columns),
        "row_count": row_count,
        "primary_keys": pks,
        "numeric_columns": numeric_cols,
        "date_columns": date_cols,
        "categorical_columns": categorical_cols,
        "foreign_keys": foreign_keys,
        "columns": columns,
        "candidate_metrics": [],
    }


# --- Pinned charts -------------------------------------------------------------------

PIN_CACHE_SECONDS = 300
MAX_PINS = 24


def create_pin(user, message_id, chart_index=0, title=""):
    """Pin one chart of a chat answer. The answer's validated query is re-run for live data."""
    from api.controllers.chatbot.services import answer_source

    message, question, connection = answer_source(user, message_id, need="use")
    if PinnedChart.objects.filter(user=user).count() >= MAX_PINS:
        raise AppError(f"You can pin up to {MAX_PINS} charts. Unpin one first.")
    position = PinnedChart.objects.filter(user=user).count()
    return PinnedChart.objects.create(
        user=user,
        connection=connection,
        title=(title or question or "Pinned chart")[:150],
        question=question,
        query=message.query,
        chart_index=max(0, int(chart_index)),
        position=position,
    )


def list_pins(user, refresh=False):
    """Pinned charts with live data (cached for a few minutes per pin)."""
    return [_pin_data(pin, refresh) for pin in PinnedChart.objects.filter(user=user).select_related("connection")]


def delete_pin(user, pin_id):
    _get_pin(user, pin_id).delete()


def move_pin(user, pin_id, position):
    pins = list(PinnedChart.objects.filter(user=user))
    pin = next((p for p in pins if str(p.pk) == str(pin_id)), None)
    if pin is None:
        raise AppError("Pinned chart not found.", status.HTTP_404_NOT_FOUND)
    pins.remove(pin)
    pins.insert(max(0, min(int(position), len(pins))), pin)
    for index, item in enumerate(pins):
        if item.position != index:
            item.position = index
            item.save(update_fields=["position"])


def _get_pin(user, pin_id):
    if not ObjectId.is_valid(str(pin_id)):
        raise AppError("Pinned chart not found.", status.HTTP_404_NOT_FOUND)
    pin = PinnedChart.objects.filter(pk=ObjectId(str(pin_id)), user=user).first()
    if pin is None:
        raise AppError("Pinned chart not found.", status.HTTP_404_NOT_FOUND)
    return pin


def _pin_data(pin, refresh):
    base = {
        "_id": str(pin.pk),
        "title": pin.title,
        "question": pin.question,
        "query": pin.query,
        "connection_id": str(pin.connection_id),
        "connection_name": pin.connection.name,
        "db_type": pin.connection.db_type,
    }
    key = f"pin:{pin.pk}:{pin.connection.updated_at.timestamp()}"
    cached = None if refresh else cache.get(key)
    if cached is None:
        cached = _run_pin(pin)
        cache.set(key, cached, PIN_CACHE_SECONDS if not cached.get("error") else 60)
    return {**base, **cached}


def _run_pin(pin):
    now = timezone.now().isoformat()
    try:
        if not connection_services.can(pin.user, pin.connection, "use"):
            raise AppError("You no longer have access to this database.")
        connection = pin.connection
        schema = connection_services.get_schema(connection)
        config = connection_services.build_config(connection)
        try:
            validated = validate_query(pin.query, connection.db_type, schema, config.max_rows)
        except QueryValidationError as exc:
            raise AppError(f"The pinned query is no longer valid: {exc}") from None
        result = connection_services.run_connector(config, "execute", validated)
        visuals = build_visuals(result)
        chart = visuals[min(pin.chart_index, len(visuals) - 1)] if visuals else None
        return {"chart": chart, "row_count": result["row_count"], "refreshed_at": now, "error": ""}
    except AppError as exc:
        return {"chart": None, "row_count": 0, "refreshed_at": now, "error": str(exc.detail)}


# --- Practice mode on imported schemas -------------------------------------------------

DIALECTS = {
    DatabaseType.POSTGRESQL: "postgres",
    DatabaseType.MYSQL: "mysql",
    DatabaseType.MSSQL: "tsql",
    DatabaseType.FILE: "sqlite",
}



