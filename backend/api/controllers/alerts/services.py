"""Alerts: watch one number from a validated query and notify the user when a condition is met.

Examples: "stock of product X is below 10", "today's sales fell 30% since the last check".
Checks run in the report scheduler loop. Like reports, each check is claimed first so it runs
once per slot even with several server processes.
"""

import logging
from datetime import timedelta

from bson import ObjectId
from django.utils import timezone
from rest_framework import status

from api.controllers.chatbot.query_validator import QueryValidationError, validate_query
from api.controllers.connections import services as connection_services
from api.controllers.notifications import services as notifications
from api.errors import AppError
from database.models import Alert, AlertFrequency, AlertOperator

logger = logging.getLogger(__name__)

ROW_COUNT = "__rows__"
INTERVALS = {AlertFrequency.HOURLY: timedelta(hours=1), AlertFrequency.DAILY: timedelta(days=1)}
DESCRIPTIONS = {
    AlertOperator.GT: "is above {t}",
    AlertOperator.LT: "is below {t}",
    AlertOperator.GTE: "is at least {t}",
    AlertOperator.LTE: "is at most {t}",
    AlertOperator.CHANGE_UP: "rose by {t}% or more",
    AlertOperator.CHANGE_DOWN: "fell by {t}% or more",
}


def list_alerts(user):
    return Alert.objects.filter(user=user).select_related("connection")


def get_alert(user, alert_id):
    if not ObjectId.is_valid(str(alert_id)):
        raise AppError("Alert not found.", status.HTTP_404_NOT_FOUND)
    alert = Alert.objects.filter(pk=ObjectId(str(alert_id)), user=user).select_related("connection").first()
    if alert is None:
        raise AppError("Alert not found.", status.HTTP_404_NOT_FOUND)
    return alert


def create_alert(user, data):
    data = dict(data)
    connection = connection_services.get_user_connection(user, data.pop("connection_id", None), need="create")
    _validate(data["query"], connection)
    return Alert.objects.create(user=user, connection=connection, next_check_at=timezone.now(), **data)


def create_from_answer(user, message_id, data):
    """An alert on one column (or the row count) of a chat answer's result."""
    from api.controllers.chatbot.services import answer_source

    message, question, connection = answer_source(user, message_id)
    column = data.get("column") or ROW_COUNT
    if column != ROW_COUNT and column not in (message.result or {}).get("columns", []):
        raise AppError("Choose a column from this answer's result.")
    data = {**data, "column": column, "query": message.query, "question": question, "connection_id": str(connection.pk)}
    data.setdefault("name", (question or "Alert")[:150])
    return create_alert(user, data)


def update_alert(alert, data):
    was_enabled = alert.is_enabled
    for field, value in data.items():
        setattr(alert, field, value)
    if "operator" in data or "column" in data:
        alert.last_value = None  # a new condition starts a fresh baseline
    if alert.is_enabled and (not was_enabled or "frequency" in data):
        alert.next_check_at = timezone.now()
    alert.save()
    return alert


def describe(alert):
    target = "Number of rows" if alert.column == ROW_COUNT else alert.column
    return f"{target} {DESCRIPTIONS[alert.operator].format(t=_number(alert.threshold))}"


def check_alert(alert, notify=True):
    """Run the alert's query once, compare, record and (when the condition holds) notify. Returns the alert."""
    now = timezone.now()
    try:
        if not connection_services.can(alert.user, alert.connection, "create"):
            raise AppError("You no longer have access to this alert's database.")
        value = _current_value(alert)
        triggered = _condition_met(alert, value)
        alert.last_status = "triggered" if triggered else "ok"
        alert.last_error = ""
        if triggered:
            alert.last_triggered_at = now
            if notify:
                _send(alert, value)
        alert.last_value = value
    except AppError as exc:
        alert.last_status = "error"
        alert.last_error = str(exc.detail)[:500]
    alert.last_checked_at = now
    alert.save(update_fields=["last_status", "last_error", "last_triggered_at", "last_value", "last_checked_at",
                              "updated_at"])
    return alert


def run_due_alerts(now=None):
    now = now or timezone.now()
    checked = []
    for alert in Alert.objects.filter(is_enabled=True, next_check_at__lte=now).select_related("connection", "user"):
        due_at = alert.next_check_at
        following = now + INTERVALS.get(alert.frequency, INTERVALS[AlertFrequency.DAILY])
        claimed = Alert.objects.filter(pk=alert.pk, is_enabled=True, next_check_at=due_at).update(next_check_at=following)
        if not claimed:
            continue
        alert.next_check_at = following
        checked.append(check_alert(alert))
    return checked


def _validate(query, connection):
    try:
        validate_query(query, connection.db_type, connection_services.get_schema(connection), 1000)
    except QueryValidationError as exc:
        raise AppError(f"The alert's query is invalid or unsafe: {exc}") from None


def _current_value(alert):
    connection = alert.connection
    schema = connection_services.get_schema(connection)
    config = connection_services.build_config(connection)
    try:
        validated = validate_query(alert.query, connection.db_type, schema, config.max_rows)
    except QueryValidationError as exc:
        raise AppError(f"The alert's query is no longer valid: {exc}") from None
    result = connection_services.run_connector(config, "execute", validated)
    if alert.column == ROW_COUNT:
        return float(result["row_count"])
    if alert.column not in result["columns"]:
        raise AppError(f'The result no longer has a "{alert.column}" column.')
    if not result["rows"]:
        raise AppError("The query returned no rows.")
    value = result["rows"][0][result["columns"].index(alert.column)]
    try:
        return float(value)
    except (TypeError, ValueError):
        raise AppError(f'"{alert.column}" is not a number ({value!r}).') from None


def _condition_met(alert, value):
    threshold = alert.threshold
    op = alert.operator
    if op == AlertOperator.GT:
        return value > threshold
    if op == AlertOperator.LT:
        return value < threshold
    if op == AlertOperator.GTE:
        return value >= threshold
    if op == AlertOperator.LTE:
        return value <= threshold
    previous = alert.last_value
    if previous is None or previous == 0:
        return False  # the first check sets the baseline
    change = (value - previous) / abs(previous) * 100
    return change >= threshold if op == AlertOperator.CHANGE_UP else change <= -threshold


def _send(alert, value):
    target = "Number of rows" if alert.column == ROW_COUNT else alert.column
    body = f"{target} is now {_number(value)}"
    if alert.operator in (AlertOperator.CHANGE_UP, AlertOperator.CHANGE_DOWN) and alert.last_value is not None:
        body += f" (was {_number(alert.last_value)})"
    body += f" on {alert.connection.name}. Condition: {describe(alert)}."
    notifications.notify(
        alert.user, "alert", f"Alert: {alert.name}", body, "alert", alert.pk, email=alert.recipient_email or None
    )


def _number(value):
    return f"{value:,.0f}" if float(value).is_integer() else f"{value:,.2f}"
