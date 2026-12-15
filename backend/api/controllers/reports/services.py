import calendar
import csv
import io
import json
import logging
import time
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from bson import ObjectId
from django.conf import settings
from django.utils import timezone
from rest_framework import status

from api.controllers.chatbot.excel_report import ReportContent, build_excel, engine_name
from api.controllers.chatbot.pdf_report import build_pdf
from api.controllers.chatbot.query_validator import QueryValidationError, validate_query
from api.controllers.connections import services as connection_services
from api.controllers.notifications import services as notifications
from api.controllers.connections.security import log_audit_event
from api.errors import AppError
from database.models import (
    ExecutionStatus,
    ReportExecution,
    ReportFormat,
    ReportFrequency,
    ScheduledReport,
)

from . import storage

logger = logging.getLogger(__name__)

# A run still marked "running" after this long was interrupted (e.g. the server restarted).
STALE_RUN_MINUTES = 30
SCHEDULE_FIELDS = {"frequency", "execution_time", "timezone"}


def list_user_reports(user):
    return ScheduledReport.objects.filter(user=user)


def get_user_report(user, report_id):
    if not ObjectId.is_valid(str(report_id)):
        raise AppError("Report not found.", status.HTTP_404_NOT_FOUND)
    report = ScheduledReport.objects.filter(pk=ObjectId(str(report_id)), user=user).first()
    if not report:
        raise AppError("Report not found.", status.HTTP_404_NOT_FOUND)
    return report


def create_report(user, data):
    data = dict(data)
    conn_id = data.pop("connection_id", None)
    if not conn_id:
        raise AppError("Choose the database this report runs on.")
    connection = connection_services.get_user_connection(user, conn_id, need="create")

    if "title" in data and "name" not in data:
        data["name"] = data.pop("title")
    if "prompt" in data and "query" not in data:
        data["query"] = data.pop("prompt")
    if "delivery_time" in data and "execution_time" not in data:
        data["execution_time"] = data.pop("delivery_time")
    if "format" in data and "output_format" not in data:
        data["output_format"] = data.pop("format")

    data.pop("description", None)
    data.pop("delivery_channel", None)
    data.pop("recipient_email", None)

    resolved_query = _validate_report_query(data["query"], connection)
    data["query"] = resolved_query

    # Times are local to the report's time zone; default to the server's (settings.TIME_ZONE).
    data.setdefault("timezone", settings.TIME_ZONE)
    report = ScheduledReport.objects.create(
        user=user,
        connection=connection,
        connection_name=connection.name,
        db_type=connection.db_type,
        next_run_at=next_run_time(
            data.get("frequency", ReportFrequency.DAILY), data.get("execution_time", "09:00"), data["timezone"]
        ),
        **data,
    )
    log_audit_event(user, "report_created", "report", report.pk, details={"name": report.name})
    return report


def create_report_from_answer(user, message_id, data):
    """Schedule a chat answer: the report re-runs the answer's validated query on its database."""
    from api.controllers.chatbot.services import answer_source

    message, question, connection = answer_source(user, message_id)
    data = dict(data)
    data.setdefault("name", (question or "Scheduled report")[:150])
    data.pop("description", None)
    data["query"] = message.query
    data["connection_id"] = str(connection.pk)
    return create_report(user, data)


def update_report(report, data):
    data = dict(data)
    conn_id = data.pop("connection_id", None)
    if conn_id is not None:
        if conn_id:
            report.connection = connection_services.get_user_connection(report.user, conn_id, need="create")
            report.connection_name = report.connection.name
            report.db_type = report.connection.db_type
        else:
            report.connection = None
            report.connection_name = ""
            report.db_type = ""

    if "title" in data:
        data["name"] = data.pop("title")
    if "prompt" in data:
        data["query"] = data.pop("prompt")
    if "delivery_time" in data:
        data["execution_time"] = data.pop("delivery_time")
    if "format" in data:
        data["output_format"] = data.pop("format")

    data.pop("description", None)
    data.pop("delivery_channel", None)
    data.pop("recipient_email", None)

    if report.connection and ("query" in data or conn_id):
        query_to_val = data.get("query", report.query)
        data["query"] = _validate_report_query(query_to_val, report.connection)

    was_enabled = report.is_enabled
    for k, v in data.items():
        setattr(report, k, v)

    if SCHEDULE_FIELDS & data.keys() or (report.is_enabled and not was_enabled):
        report.next_run_at = next_run_time(report.frequency, report.execution_time, report.timezone)

    report.save()
    log_audit_event(report.user, "report_updated", "report", report.pk, details={"name": report.name})
    return report


def delete_report(report):
    rep_id = report.pk
    user = report.user
    name = report.name
    report.delete()  # executions (and their files, see database.apps) go with it
    log_audit_event(user, "report_deleted", "report", rep_id, details={"name": name})


def toggle_report(report):
    report.is_enabled = not report.is_enabled
    if report.is_enabled:
        # A paused report resumes at its next slot instead of catching up on missed ones.
        report.next_run_at = next_run_time(report.frequency, report.execution_time, report.timezone)
    report.save(update_fields=["is_enabled", "next_run_at", "updated_at"])
    return report


def list_report_executions(user, report_id=None):
    qs = ReportExecution.objects.filter(user=user)
    if report_id and ObjectId.is_valid(str(report_id)):
        qs = qs.filter(report_id=ObjectId(str(report_id)))
    return qs[:100]


def get_report_execution(user, execution_id):
    if not ObjectId.is_valid(str(execution_id)):
        raise AppError("Execution not found.", status.HTTP_404_NOT_FOUND)
    execution = ReportExecution.objects.filter(pk=ObjectId(str(execution_id)), user=user).first()
    if not execution:
        raise AppError("Execution not found.", status.HTTP_404_NOT_FOUND)
    return execution


def read_execution_file(execution):
    """Decrypted contents of a run's file, or a 404 when it has expired or never existed."""
    data = storage.read(execution.file_path) if execution.file_path else None
    if data is None:
        raise AppError("Report file is no longer available on the server.", status.HTTP_404_NOT_FOUND)
    return data


def run_report(report):
    """Execute a report now, store its encrypted file and record the run. Doesn't change the schedule."""
    if not report.connection:
        raise AppError("Report has no valid database connection configured.")
    if not connection_services.can(report.user, report.connection, "create"):
        raise AppError("You no longer have access to this report's database.", status.HTTP_403_FORBIDDEN)

    _fail_stale_runs(report)
    if ReportExecution.objects.filter(report=report, status=ExecutionStatus.RUNNING).exists():
        raise AppError("This report is currently running.")

    execution = ReportExecution.objects.create(
        report=report,
        user=report.user,
        status=ExecutionStatus.RUNNING,
    )

    start_time = time.time()
    try:
        connection = report.connection
        schema = connection_services.get_schema(connection)
        config = connection_services.build_config(connection)

        validated = validate_query(report.query, connection.db_type, schema, config.max_rows)
        result = connection_services.run_connector(config, "execute", validated)

        local_now = timezone.now().astimezone(_zone(report.timezone))
        safe_name = "".join(c for c in report.name if c.isalnum() or c in (" ", "_", "-")).strip().replace(" ", "_")
        extension, data = _render_report_file(report, result)

        execution.status = ExecutionStatus.COMPLETED
        execution.row_count = result.get("row_count", 0)
        execution.result_summary = {
            "columns": result.get("columns", []),
            "row_count": result.get("row_count", 0),
            "truncated": result.get("truncated", False),
        }
        execution.file_name = f"{safe_name or 'report'}_{local_now:%Y%m%d_%H%M}.{extension}"
        execution.file_path = storage.save(data)
        execution.file_size_bytes = len(data)
        execution.duration_ms = int((time.time() - start_time) * 1000)
        execution.completed_at = timezone.now()
        execution.save()

        report.last_run_at = timezone.now()
        report.last_run_status = "ok"
        report.save(update_fields=["last_run_at", "last_run_status", "updated_at"])

        log_audit_event(
            report.user,
            "report_executed",
            "report",
            report.pk,
            status="success",
            details={"file_name": execution.file_name, "row_count": execution.row_count},
        )
        _deliver(report, execution, data)
        return execution

    except Exception as exc:
        message = str(exc.detail) if isinstance(exc, AppError) else str(exc)
        execution.status = ExecutionStatus.FAILED
        execution.error_message = message[:500]
        execution.duration_ms = int((time.time() - start_time) * 1000)
        execution.completed_at = timezone.now()
        execution.save()

        report.last_run_at = timezone.now()
        report.last_run_status = "error"
        report.save(update_fields=["last_run_at", "last_run_status", "updated_at"])

        log_audit_event(
            report.user,
            "report_executed",
            "report",
            report.pk,
            status="failure",
            details={"error": message[:500]},
        )
        notifications.notify(
            report.user, "report", f"Report failed: {report.name}", message[:500], "report", report.pk
        )
        raise AppError(f"Report execution failed: {message}") from None


def run_due_reports(now=None):
    """Run every enabled report whose time has come.

    Each run is claimed first by moving `next_run_at` forward atomically, so a report runs
    once per slot even with several server processes, and a failing report waits for its
    next slot instead of being retried every minute.
    """
    now = now or timezone.now()
    executed = []
    for report in ScheduledReport.objects.filter(is_enabled=True, next_run_at__lte=now):
        due_at = report.next_run_at
        following = next_run_time(report.frequency, report.execution_time, report.timezone, previous=due_at, now=now)
        claimed = ScheduledReport.objects.filter(pk=report.pk, is_enabled=True, next_run_at=due_at).update(
            next_run_at=following
        )
        if not claimed:
            continue  # another process took it, or it was edited meanwhile
        report.next_run_at = following
        try:
            executed.append(run_report(report))
        except AppError as exc:
            logger.warning("Scheduled report %s failed: %s", report.pk, exc.detail)
    return executed


# --- Schedule ---------------------------------------------------------------------


def next_run_time(frequency, execution_time, tz_name, previous=None, now=None):
    """The next time a report should run, in UTC.

    `execution_time` (HH:MM) is local to `tz_name`. Without `previous` this is the next
    occurrence of that time; after a run, weekly and monthly reports move on from the slot
    that just ran, so they keep their weekday / day of month.
    """
    now = now or timezone.now()
    tz = _zone(tz_name)
    hour, minute = parse_time(execution_time)

    if previous is not None and frequency in (ReportFrequency.WEEKLY, ReportFrequency.MONTHLY):
        local = previous.astimezone(tz)
        candidate = datetime(local.year, local.month, local.day, hour, minute, tzinfo=tz)
        while candidate <= now:
            candidate = _advance(candidate, frequency)
        return candidate.astimezone(ZoneInfo("UTC"))

    local_now = now.astimezone(tz)
    candidate = datetime(local_now.year, local_now.month, local_now.day, hour, minute, tzinfo=tz)
    if candidate <= now:
        candidate += timedelta(days=1)
    return candidate.astimezone(ZoneInfo("UTC"))


def parse_time(value):
    """(hour, minute) from "HH:MM"; raises ValueError for anything else."""
    hour_text, minute_text = str(value).strip().split(":")
    hour, minute = int(hour_text), int(minute_text)
    if not (0 <= hour <= 23 and 0 <= minute <= 59):
        raise ValueError(value)
    return hour, minute


def _advance(moment, frequency):
    if frequency == ReportFrequency.WEEKLY:
        return moment + timedelta(days=7)
    year, month = (moment.year + 1, 1) if moment.month == 12 else (moment.year, moment.month + 1)
    day = min(moment.day, calendar.monthrange(year, month)[1])
    return moment.replace(year=year, month=month, day=day)


def _zone(tz_name):
    try:
        return ZoneInfo(tz_name or settings.TIME_ZONE)
    except (KeyError, ValueError):
        return ZoneInfo("UTC")


# --- Helpers ------------------------------------------------------------------------


def _validate_report_query(query, connection):
    schema = connection_services.get_schema(connection)
    try:
        validate_query(query, connection.db_type, schema, settings.QUERY_MAX_ROWS)
        return query
    except QueryValidationError as qve:
        from api.controllers.chatbot import llm
        try:
            generated = llm.generate_query(query, connection.db_type, schema)
            if generated and generated.get("query"):
                resolved = generated["query"]
                validate_query(resolved, connection.db_type, schema, settings.QUERY_MAX_ROWS)
                return resolved
        except Exception:
            pass
        raise AppError(f"Report query is invalid or unsafe: {qve}") from None


CONTENT_TYPES = {
    "csv": "text/csv",
    "json": "application/json",
    "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "pdf": "application/pdf",
}


def _deliver(report, execution, data):
    """Tell the user the report is ready."""
    rows = f"{execution.row_count} row{'s' if execution.row_count != 1 else ''}"
    notifications.notify(
        report.user,
        "report",
        f"Report ready: {report.name}",
        f"{rows} from {report.connection_name}.",
        "report",
        report.pk,
    )


def _fail_stale_runs(report):
    cutoff = timezone.now() - timedelta(minutes=STALE_RUN_MINUTES)
    ReportExecution.objects.filter(
        report=report, status=ExecutionStatus.RUNNING, started_at__lt=cutoff
    ).update(status=ExecutionStatus.FAILED, error_message="The run was interrupted.", completed_at=timezone.now())


def _render_report_file(report, result):
    """(extension, bytes) of the report file. Excel and PDF use the branded DataFluent report layout."""
    columns = result.get("columns", [])
    rows = result.get("rows", [])

    if report.output_format == ReportFormat.JSON:
        data = [dict(zip(columns, row)) for row in rows]
        return "json", json.dumps(data, indent=2, default=str).encode()

    if report.output_format in (ReportFormat.EXCEL, ReportFormat.PDF):
        content = ReportContent.for_result(
            result,
            title=report.name,
            question=report.query,
            database=f"{report.connection_name} ({engine_name(report.db_type)})",
            query=report.query,
        )
        if report.output_format == ReportFormat.PDF:
            return "pdf", build_pdf(content)
        return "xlsx", build_excel(content)

    buffer = io.StringIO()
    writer = csv.writer(buffer)
    writer.writerow(columns)
    for row in rows:
        writer.writerow([_cell(v) for v in row])
    return "csv", buffer.getvalue().encode("utf-8-sig")  # BOM so Excel reads UTF-8 correctly


def _cell(value):
    """Spreadsheet-safe value: nested data as text, and text that would start a formula escaped."""
    if isinstance(value, (dict, list)):
        value = json.dumps(value, default=str)
    if isinstance(value, str) and value[:1] in ("=", "+", "-", "@", "\t", "\r"):
        return "'" + value
    return value
