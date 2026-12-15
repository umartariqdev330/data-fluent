"""Scheduled report timing and storage, and dashboard row counts."""

import shutil
import tempfile
from datetime import datetime, timedelta
from pathlib import Path
from unittest.mock import patch
from zoneinfo import ZoneInfo

from django.core.cache import cache
from django.test import SimpleTestCase, TestCase, override_settings
from django.utils import timezone
from rest_framework import status

from api.controllers.reports import services as report_services
from api.controllers.reports import storage
from api.errors import AppError
from database.models import DatabaseConnection, ExecutionStatus, ReportExecution, ScheduledReport

from .helpers import client_for, make_user

UTC = ZoneInfo("UTC")
KARACHI = ZoneInfo("Asia/Karachi")
SCHEMA = {"dialect": "postgres", "tables": [{"name": "sales", "columns": [{"name": "region"}, {"name": "total"}]}]}
RESULT = {"columns": ["region", "total"], "rows": [["North", 120], ["=cmd", 5]], "row_count": 2, "truncated": False}


class NextRunTimeTests(SimpleTestCase):
    def test_time_is_local_to_the_report_time_zone(self):
        now = datetime(2026, 10, 20, 2, 0, tzinfo=UTC)  # 07:00 in Karachi
        nxt = report_services.next_run_time("daily", "09:00", "Asia/Karachi", now=now)
        self.assertEqual(nxt.astimezone(KARACHI), datetime(2026, 10, 20, 9, 0, tzinfo=KARACHI))

    def test_daily_moves_to_tomorrow_once_the_time_has_passed(self):
        now = datetime(2026, 10, 20, 6, 0, tzinfo=UTC)  # 11:00 in Karachi
        nxt = report_services.next_run_time("daily", "09:00", "Asia/Karachi", now=now)
        self.assertEqual(nxt.astimezone(KARACHI), datetime(2026, 10, 21, 9, 0, tzinfo=KARACHI))

    def test_first_weekly_run_is_the_next_occurrence_not_a_week_later(self):
        now = datetime(2026, 10, 20, 2, 0, tzinfo=UTC)
        nxt = report_services.next_run_time("weekly", "09:00", "Asia/Karachi", now=now)
        self.assertEqual(nxt.astimezone(KARACHI).date(), datetime(2026, 10, 20).date())

    def test_weekly_keeps_its_weekday_after_a_run(self):
        previous = datetime(2026, 10, 20, 4, 0, tzinfo=UTC)  # Tuesday 09:00 Karachi
        nxt = report_services.next_run_time("weekly", "09:00", "Asia/Karachi", previous=previous, now=previous)
        self.assertEqual(nxt.astimezone(KARACHI), datetime(2026, 10, 27, 9, 0, tzinfo=KARACHI))

    def test_monthly_clamps_to_the_last_day_of_short_months(self):
        previous = datetime(2027, 1, 31, 9, 0, tzinfo=UTC)
        nxt = report_services.next_run_time("monthly", "09:00", "UTC", previous=previous, now=previous)
        self.assertEqual(nxt, datetime(2027, 2, 28, 9, 0, tzinfo=UTC))

    def test_missed_slots_are_skipped(self):
        previous = datetime(2026, 9, 1, 9, 0, tzinfo=UTC)
        now = datetime(2026, 10, 20, 12, 0, tzinfo=UTC)
        nxt = report_services.next_run_time("weekly", "09:00", "UTC", previous=previous, now=now)
        self.assertGreater(nxt, now)
        self.assertEqual(nxt.weekday(), previous.weekday())


class ScheduledReportRunTests(TestCase):
    def setUp(self):
        cache.clear()
        self.reports_dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.reports_dir, ignore_errors=True)
        override = override_settings(REPORTS_DIR=Path(self.reports_dir), TIME_ZONE="Asia/Karachi")
        override.enable()
        self.addCleanup(override.disable)

        self.user = make_user("reports@example.com")
        self.client = client_for(self.user)
        self.connection = DatabaseConnection.objects.create(
            user=self.user, name="Shop", db_type="postgresql", host="db.example.com", port=5432, database_name="shop"
        )
        for target, value in (("get_schema", SCHEMA), ("run_connector", RESULT)):
            patcher = patch(f"api.controllers.connections.services.{target}", return_value=value)
            self.mock = patcher.start()
            self.addCleanup(patcher.stop)

    def _report(self, **extra):
        data = {
            "name": "Daily sales",
            "connection_id": str(self.connection.pk),
            "query": "SELECT region, total FROM sales",
            "execution_time": "09:00",
        }
        data.update(extra)
        response = self.client.post("/api/reports/", data, format="json")
        self.assertEqual(response.status_code, status.HTTP_201_CREATED, response.data)
        return ScheduledReport.objects.get(pk=response.data["_id"])

    def test_report_defaults_to_the_server_time_zone(self):
        report = self._report()
        self.assertEqual(report.timezone, "Asia/Karachi")
        self.assertEqual(report.next_run_at.astimezone(KARACHI).strftime("%H:%M"), "09:00")

    def test_bad_time_or_time_zone_is_rejected(self):
        for extra in ({"execution_time": "25:00"}, {"execution_time": "9am"}, {"timezone": "Mars/Base"}):
            data = {"name": "x", "connection_id": str(self.connection.pk), "query": "SELECT 1", **extra}
            response = self.client.post("/api/reports/", data, format="json")
            self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST, extra)

    def test_due_report_runs_once_and_its_file_is_encrypted(self):
        report = self._report(output_format="csv")
        ScheduledReport.objects.filter(pk=report.pk).update(next_run_at=timezone.now() - timedelta(minutes=1))

        executed = report_services.run_due_reports()
        self.assertEqual(len(executed), 1)
        self.assertEqual(report_services.run_due_reports(), [])  # claimed: not run again

        report.refresh_from_db()
        self.assertGreater(report.next_run_at, timezone.now())
        execution = executed[0]
        self.assertEqual(execution.status, ExecutionStatus.COMPLETED)

        stored = Path(self.reports_dir) / execution.file_path
        self.assertNotIn(b"North", stored.read_bytes())  # encrypted at rest

        response = self.client.get(f"/api/reports/executions/{execution.pk}/download/")
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        text = response.content.decode("utf-8-sig")
        self.assertIn("North", text)
        self.assertIn("'=cmd", text)  # formula-like text is neutralised

    def test_failing_report_waits_for_its_next_slot(self):
        report = self._report()
        ScheduledReport.objects.filter(pk=report.pk).update(next_run_at=timezone.now() - timedelta(minutes=1))
        with patch("api.controllers.connections.services.run_connector", side_effect=AppError("down")):
            self.assertEqual(report_services.run_due_reports(), [])
        report.refresh_from_db()
        self.assertEqual(report.last_run_status, "error")
        self.assertGreater(report.next_run_at, timezone.now())

    def test_interrupted_run_does_not_block_the_report(self):
        report = self._report()
        stale = ReportExecution.objects.create(report=report, user=self.user, status=ExecutionStatus.RUNNING)
        ReportExecution.objects.filter(pk=stale.pk).update(started_at=timezone.now() - timedelta(hours=2))

        report_services.run_report(report)
        stale.refresh_from_db()
        self.assertEqual(stale.status, ExecutionStatus.FAILED)

    def test_deleting_a_report_deletes_its_files(self):
        report = self._report()
        execution = report_services.run_report(report)
        stored = Path(self.reports_dir) / execution.file_path
        self.assertTrue(stored.exists())

        self.client.delete(f"/api/reports/{report.pk}/")
        self.assertFalse(stored.exists())

    def test_expired_files_are_removed(self):
        execution = report_services.run_report(self._report())
        ReportExecution.objects.filter(pk=execution.pk).update(started_at=timezone.now() - timedelta(days=90))

        self.assertEqual(storage.delete_expired(), 1)
        response = self.client.get(f"/api/reports/executions/{execution.pk}/download/")
        self.assertEqual(response.status_code, status.HTTP_404_NOT_FOUND)

    def test_other_users_cannot_download_a_report(self):
        execution = report_services.run_report(self._report())
        other = client_for(make_user("other@example.com"))
        response = other.get(f"/api/reports/executions/{execution.pk}/download/")
        self.assertEqual(response.status_code, status.HTTP_404_NOT_FOUND)

    def test_create_report_with_aliases(self):
        res = self.client.post("/api/reports/", {
            "title": "Weekly Sales Report",
            "prompt": "SELECT region, total FROM sales",
            "frequency": "weekly",
            "delivery_time": "14:30",
            "format": "json",
            "connection_id": str(self.connection.pk),
        }, format="json")
        self.assertEqual(res.status_code, status.HTTP_201_CREATED)
        self.assertEqual(res.data["name"], "Weekly Sales Report")
        self.assertEqual(res.data["execution_time"], "14:30")
        self.assertEqual(res.data["output_format"], "json")

    def test_natural_language_prompt_resolves(self):
        with patch("api.controllers.chatbot.llm.generate_query", return_value={"query": "SELECT region, total FROM sales"}):
            res = self.client.post("/api/reports/", {
                "title": "Sales By Region",
                "prompt": "Show me total sales by region",
                "frequency": "daily",
                "delivery_time": "09:00",
                "format": "csv",
                "connection_id": str(self.connection.pk),
            }, format="json")
            self.assertEqual(res.status_code, status.HTTP_201_CREATED)
            self.assertEqual(res.data["query"], "SELECT region, total FROM sales")



class DashboardRowCountTests(TestCase):
    def setUp(self):
        cache.clear()
        self.user = make_user("dash-counts@example.com")
        self.client = client_for(self.user)
        DatabaseConnection.objects.create(
            user=self.user, name="Docs", db_type="mongodb", host="db.example.com", port=27017, database_name="shop"
        )

    def test_one_count_lookup_per_connection_and_mongo_fields_are_columns(self):
        schema = {"collections": [
            {"name": "orders", "fields": [{"name": "total", "types": ["float"]}, {"name": "status", "types": ["str"]}]},
            {"name": "customers", "fields": [{"name": "email", "types": ["str"]}]},
        ]}
        with patch("api.controllers.connections.services.get_schema", return_value=schema), patch(
            "api.controllers.connections.services.get_row_counts", return_value={"orders": 25, "customers": 9}
        ) as counts:
            data = self.client.get("/api/dashboard/overview/").data

        self.assertEqual(counts.call_count, 1)
        self.assertEqual(data["total_columns"], 3)
        orders = next(t for t in data["tables"] if t["name"] == "orders")
        self.assertEqual(orders["row_count"], 25)
        self.assertEqual(orders["numeric_columns"], ["total"])

    def test_unreachable_database_is_not_retried_on_every_load(self):
        with patch("api.controllers.connections.services.get_schema", side_effect=AppError("down")) as schema:
            self.client.get("/api/dashboard/overview/")
            self.client.get("/api/dashboard/overview/")
        self.assertEqual(schema.call_count, 1)
