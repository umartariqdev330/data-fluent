"""Teams, glossary, language, feedback, sharing, PDF, alerts, notifications, pins, practice mode,
usage, two-factor sign-in, file uploads and SSH settings.

Queries run against a real MongoDB (the local server) with the LLM mocked.
"""

import io
import json
import shutil
import tempfile
from datetime import timedelta
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import pyotp
from django.core import mail
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase, override_settings
from django.utils import timezone
from openpyxl import Workbook
from pymongo import MongoClient
from rest_framework import status
from rest_framework.test import APIClient

from api.controllers.chatbot.query_validator import QueryValidationError, validate_query
from api.controllers.connections import services as connection_services
from database.models import DatabaseConnection, ShareLink, UsageEvent

from .helpers import client_for, fake_llm_response, make_user

EXTERNAL_DB = "datafluent_test_features"
CALL_MODEL = "api.controllers.chatbot.llm._call_model"
STATUS_QUERY = json.dumps({
    "collection": "orders",
    "operation": "aggregate",
    "pipeline": [
        {"$group": {"_id": "$status", "orders": {"$sum": 1}, "revenue": {"$sum": "$total"}}},
        {"$project": {"status": "$_id", "_id": 0, "orders": 1, "revenue": 1}},
        {"$sort": {"orders": -1}},
    ],
})
COUNT_QUERY = json.dumps({"collection": "orders", "operation": "count", "filter": {"status": "delivered"}})


def with_usage(response, input_tokens=120, output_tokens=30):
    response.usage = SimpleNamespace(input_tokens=input_tokens, output_tokens=output_tokens)
    return response


class FeatureTestCase(TestCase):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.mongo = MongoClient("localhost", 27017)
        db = cls.mongo[EXTERNAL_DB]
        db.orders.drop()
        db.orders.insert_many(
            [{"status": "delivered", "total": 100.0 + i} for i in range(5)]
            + [{"status": "cancelled", "total": 50.0} for _ in range(2)]
        )

    @classmethod
    def tearDownClass(cls):
        cls.mongo.drop_database(EXTERNAL_DB)
        cls.mongo.close()
        super().tearDownClass()

    def setUp(self):
        cache.clear()
        settings_override = override_settings(ALLOW_PRIVATE_DB_HOSTS=True, OPENAI_API_KEY="test-key")
        settings_override.enable()
        self.addCleanup(settings_override.disable)
        self.owner = make_user("owner@example.com")
        self.api = client_for(self.owner)
        self.connection_id = self.api.post("/api/connections/", {
            "name": "Shop", "db_type": "mongodb", "host": "localhost", "port": 27017, "database_name": EXTERNAL_DB,
        }, format="json").data["_id"]

    def ask(self, client=None, query=STATUS_QUERY, **extra):
        with patch(CALL_MODEL, return_value=with_usage(fake_llm_response(query=query))) as llm:
            response = (client or self.api).post("/api/chat/messages/", {
                "connection_id": self.connection_id, "message": "Orders by status", **extra,
            }, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        return response.data["reply"], llm


class TeamTests(FeatureTestCase):
    def join(self, email, role):
        member = make_user(email)
        client = client_for(member)
        invite = self.api.post("/api/team/", {"email": email, "role": role}, format="json")
        self.assertEqual(invite.status_code, status.HTTP_201_CREATED, invite.data)
        accepted = client.post(f"/api/team/{invite.data['_id']}/accept/")
        self.assertEqual(accepted.status_code, 200, accepted.data)
        return member, client, invite.data["_id"]

    def test_viewer_can_ask_but_not_create_or_manage(self):
        _, viewer, _ = self.join("viewer@example.com", "viewer")
        listed = viewer.get("/api/connections/").data
        self.assertEqual([(c["name"], c["access_role"]) for c in listed], [("Shop", "viewer")])
        self.assertEqual(listed[0]["owner_name"], "owner")

        reply, _ = self.ask(viewer)
        self.assertEqual(reply["status"], "ok")

        patched = viewer.patch(f"/api/connections/{self.connection_id}/", {"name": "x"}, format="json")
        self.assertEqual(patched.status_code, status.HTTP_403_FORBIDDEN)
        report = viewer.post(f"/api/reports/from-answer/{reply['_id']}/", {"name": "r"}, format="json")
        self.assertEqual(report.status_code, status.HTTP_403_FORBIDDEN)

    def test_admin_can_manage_and_removal_revokes_access(self):
        _, admin, member_id = self.join("admin@example.com", "admin")
        patched = admin.patch(f"/api/connections/{self.connection_id}/", {"name": "Shop 2"}, format="json")
        self.assertEqual(patched.status_code, 200, patched.data)

        self.api.delete(f"/api/team/{member_id}/")
        self.assertEqual(admin.get("/api/connections/").data, [])
        self.assertEqual(admin.get(f"/api/connections/{self.connection_id}/").status_code, 404)

    def test_invitation_before_signup_is_found_by_email(self):
        self.api.post("/api/team/", {"email": "later@example.com", "role": "analyst"}, format="json")
        later = client_for(make_user("later@example.com"))
        self.assertEqual(len(later.get("/api/team/").data["invitations"]), 1)


class LanguageTests(FeatureTestCase):
    def test_language_reaches_the_prompt_but_data_does_not(self):
        _, llm = self.ask(language="roman_ur")
        system_prompt = llm.call_args.args[0]
        self.assertIn("Roman Urdu", system_prompt)
        self.assertNotIn("104.0", json.dumps([c.args for c in llm.call_args_list]))


class FeedbackAndAdminTests(FeatureTestCase):
    def test_rating_shows_in_admin_feedback_for_staff_only(self):
        reply, _ = self.ask()
        rated = self.api.post(f"/api/chat/messages/{reply['_id']}/feedback/", {"value": "down", "comment": "wrong"},
                              format="json")
        self.assertEqual(rated.data["feedback"], "down")
        self.assertEqual(self.api.get("/api/admin-panel/overview/").status_code, status.HTTP_403_FORBIDDEN)

        staff = make_user("staff@example.com")
        staff.is_staff = True
        staff.save()
        admin = client_for(staff)
        overview = admin.get("/api/admin-panel/overview/").data
        self.assertEqual(overview["thumbs_down_30d"], 1)
        self.assertEqual(overview["questions_24h"], 1)
        self.assertEqual(admin.get("/api/admin-panel/feedback/").data[0]["comment"], "wrong")

        # Deactivating an account signs it out.
        admin.patch(f"/api/admin-panel/users/{self.owner.pk}/", {"is_active": False}, format="json")
        self.assertEqual(self.api.get("/api/auth/me/").status_code, status.HTTP_401_UNAUTHORIZED)


class UsageTests(FeatureTestCase):
    def test_questions_record_tokens_and_cost(self):
        # Mock the OpenAI client (not _call_model) so the real token-counting code runs.
        with patch("api.controllers.chatbot.llm.openai.OpenAI") as client:
            client.return_value.responses.create.return_value = with_usage(fake_llm_response(query=STATUS_QUERY))
            self.api.post("/api/chat/messages/", {"connection_id": self.connection_id, "message": "Orders by status"},
                          format="json")
        event = UsageEvent.objects.get(user=self.owner)
        self.assertEqual((event.kind, event.ai_calls, event.input_tokens, event.output_tokens), ("question", 1, 120, 30))
        self.assertGreater(event.cost_usd, 0)
        usage = self.api.get("/api/app/usage/").data
        self.assertEqual(usage["today"]["actions"], 1)
        self.assertEqual(usage["by_kind"], {"question": 1})


class ExportAndShareTests(FeatureTestCase):
    def test_pdf_export_and_public_share_link(self):
        reply, _ = self.ask()
        pdf = self.api.get(f"/api/chat/messages/{reply['_id']}/export/?type=pdf")
        self.assertEqual(pdf.status_code, 200)
        self.assertTrue(pdf.content.startswith(b"%PDF"))

        link = self.api.post(f"/api/chat/messages/{reply['_id']}/share/", {"format": "pdf", "days": 3},
                             format="json").data
        public = APIClient()
        path = link["url"].split("testserver", 1)[1]
        downloaded = public.get(path)
        self.assertEqual(downloaded.status_code, 200)
        self.assertTrue(downloaded.content.startswith(b"%PDF"))
        self.assertEqual(ShareLink.objects.get().downloads, 1)

        self.api.delete(f"/api/chat/share-links/{link['_id']}/")
        self.assertEqual(public.get(path).status_code, 404)
        self.assertEqual(public.get("/api/share/not-a-token/").status_code, 404)

    def test_expired_link_stops_working(self):
        reply, _ = self.ask()
        link = self.api.post(f"/api/chat/messages/{reply['_id']}/share/", {}, format="json").data
        ShareLink.objects.update(expires_at=timezone.now() - timedelta(minutes=1))
        self.assertEqual(APIClient().get(link["url"].split("testserver", 1)[1]).status_code, 404)


class PinAndDashboardTests(FeatureTestCase):
    def test_pinned_chart_reruns_live(self):
        reply, _ = self.ask()
        pinned = self.api.post("/api/dashboard/pins/", {"message_id": reply["_id"]}, format="json")
        self.assertEqual(pinned.status_code, 201, pinned.data)

        self.mongo[EXTERNAL_DB].orders.insert_one({"status": "returned", "total": 1.0})
        self.addCleanup(self.mongo[EXTERNAL_DB].orders.delete_many, {"status": "returned"})
        pins = self.api.get("/api/dashboard/pins/?refresh=1").data
        self.assertEqual(pins[0]["error"], "")
        self.assertEqual(pins[0]["row_count"], 3)  # the new status shows up
        self.assertIsNotNone(pins[0]["chart"])

        overview = self.api.get("/api/dashboard/overview/").data
        self.assertEqual((overview["pinned_count"], overview["questions_this_week"]), (1, 1))





class TwoFactorTests(TestCase):
    def setUp(self):
        self.user = make_user("secure@example.com")
        self.api = client_for(self.user)

    def login(self):
        return APIClient().post("/api/auth/login/", {"email": "secure@example.com", "password": "S3cure-pass!"},
                                format="json")

    def test_setup_enable_and_two_step_sign_in(self):
        secret = self.api.post("/api/auth/2fa/setup/").data["secret"]
        self.assertEqual(self.api.post("/api/auth/2fa/enable/", {"code": "000000"}, format="json").status_code, 400)
        enabled = self.api.post("/api/auth/2fa/enable/", {"code": pyotp.TOTP(secret).now()}, format="json").data
        self.assertTrue(enabled["user"]["two_factor_enabled"])
        recovery = enabled["recovery_codes"][0]

        first = self.login().data
        self.assertTrue(first["two_factor_required"])
        self.assertNotIn("token", first)
        bad = APIClient().post("/api/auth/2fa/verify/", {"challenge": first["challenge"], "code": "123456"}, format="json")
        self.assertEqual(bad.status_code, 401)
        good = APIClient().post("/api/auth/2fa/verify/",
                                {"challenge": first["challenge"], "code": pyotp.TOTP(secret).now()}, format="json")
        self.assertEqual(good.status_code, 200)
        self.assertIn("token", good.data)

        # A challenge works once; recovery codes work once.
        again = APIClient().post("/api/auth/2fa/verify/", {"challenge": first["challenge"], "code": recovery}, format="json")
        self.assertEqual(again.status_code, 401)
        for expected in (200, 401):
            challenge = self.login().data["challenge"]
            response = APIClient().post("/api/auth/2fa/verify/", {"challenge": challenge, "code": recovery}, format="json")
            self.assertEqual(response.status_code, expected)


class FileUploadTests(TestCase):
    def setUp(self):
        cache.clear()
        self.uploads = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.uploads, ignore_errors=True)
        override = override_settings(UPLOADS_DIR=Path(self.uploads))
        override.enable()
        self.addCleanup(override.disable)
        self.api = client_for(make_user("files@example.com"))

    def upload(self, name, data):
        return self.api.post("/api/connections/upload/", {"file": SimpleUploadedFile(name, data)}, format="multipart")

    def run_sql(self, connection_id, sql):
        """Validate and run SQL exactly as the chat does, on the uploaded file."""
        connection = DatabaseConnection.objects.get(pk=connection_id)
        schema = connection_services.get_schema(connection)
        validated = validate_query(sql, connection.db_type, schema, 100)
        return connection_services.run_connector(connection_services.build_config(connection), "execute", validated)

    def test_csv_becomes_a_queryable_encrypted_table(self):
        csv_data = b"Region,Sales,Order Date\nNorth,1200,2026-01-05\nSouth,800,05/02/2026\nNorth,300,2026-03-01\n"
        response = self.upload("sales.csv", csv_data)
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data["tables"], [{"name": "sales", "rows": 3, "columns": 3}])
        connection_id = response.data["connection"]["_id"]
        stored = list(Path(self.uploads).iterdir())
        self.assertEqual(len(stored), 1)
        self.assertNotIn(b"North", stored[0].read_bytes())  # encrypted at rest

        result = self.run_sql(connection_id, "SELECT region, SUM(sales) AS total FROM sales GROUP BY region ORDER BY total DESC")
        self.assertEqual(result["rows"], [["North", 1500], ["South", 800]])
        dates = self.run_sql(connection_id, "SELECT order_date FROM sales ORDER BY order_date")
        self.assertEqual(dates["rows"][1], ["2026-02-05"])  # day-first dates normalised to ISO

        self.api.delete(f"/api/connections/{connection_id}/")
        self.assertEqual(list(Path(self.uploads).iterdir()), [])  # deleting removes the file

    def test_excel_sheets_become_tables_and_writes_are_impossible(self):
        workbook = Workbook()
        workbook.active.title = "Products"
        workbook.active.append(["name", "price"])
        workbook.active.append(["Pen", 2.5])
        sheet = workbook.create_sheet("2024 Stock")
        sheet.append(["name", "qty"])
        sheet.append(["Pen", 40])
        buffer = io.BytesIO()
        workbook.save(buffer)
        response = self.upload("shop.xlsx", buffer.getvalue())
        self.assertEqual({t["name"] for t in response.data["tables"]}, {"products", "t_2024_stock"})

        with self.assertRaises(QueryValidationError):
            self.run_sql(response.data["connection"]["_id"], "DELETE FROM products")
        with self.assertRaises(QueryValidationError):
            self.run_sql(response.data["connection"]["_id"], "SELECT load_extension('x')")

    def test_bad_files_are_rejected(self):
        self.assertEqual(self.upload("notes.pdf", b"%PDF").status_code, 400)
        self.assertEqual(self.upload("empty.csv", b"").status_code, 400)


class SshSettingsTests(TestCase):
    def setUp(self):
        self.api = client_for(make_user("ssh@example.com"))
        self.base = {"name": "Behind bastion", "db_type": "postgresql", "host": "10.0.0.5", "port": 5432,
                     "database_name": "shop", "username": "reader", "password": "p", "ssh_enabled": True}

    def test_tunnel_needs_host_user_and_a_secret_which_is_never_returned(self):
        missing = self.api.post("/api/connections/", self.base, format="json")
        self.assertEqual(missing.status_code, 400)
        created = self.api.post("/api/connections/", {
            **self.base, "ssh_host": "bastion.example.com", "ssh_username": "jump", "ssh_password": "tunnel-secret",
        }, format="json")
        self.assertEqual(created.status_code, 201, created.data)
        self.assertTrue(created.data["has_ssh_password"])
        self.assertNotIn("tunnel-secret", json.dumps(created.data))

        config = connection_services.build_config(DatabaseConnection.objects.get(pk=created.data["_id"]))
        self.assertEqual((config.ssh_host, config.ssh_username, config.ssh_password), ("bastion.example.com", "jump", "tunnel-secret"))
