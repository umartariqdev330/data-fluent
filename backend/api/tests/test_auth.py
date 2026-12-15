import re
from datetime import timedelta

from django.core import mail
from django.core.cache import cache
from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from api.controllers.auth.services import issue_token
from database.models import AuthToken, DatabaseConnection, Feedback, PasswordResetCode, User

from .helpers import client_for, make_user


class AuthTests(TestCase):
    def setUp(self):
        cache.clear()  # reset throttling
        self.client = APIClient()

    def test_register_returns_token_and_user_with_mongo_id(self):
        response = self.client.post("/api/auth/register/", {"email": "Bob@Example.com", "password": "S3cure-pass!"},
                                    format="json")
        self.assertEqual(response.status_code, 201)
        self.assertIn("token", response.data)
        self.assertEqual(response.data["user"]["email"], "bob@example.com")
        self.assertEqual(len(response.data["user"]["_id"]), 24)  # ObjectId hex
        self.assertNotIn("password", response.data["user"])

    def test_register_rejects_duplicate_email_and_weak_password(self):
        make_user("bob@example.com")
        dup = self.client.post("/api/auth/register/", {"email": "bob@example.com", "password": "S3cure-pass!"},
                               format="json")
        weak = self.client.post("/api/auth/register/", {"email": "new@example.com", "password": "123"}, format="json")
        self.assertEqual(dup.status_code, 400)
        self.assertEqual(weak.status_code, 400)
        self.assertIn("password", weak.data["details"])

    def test_login_with_invalid_credentials(self):
        make_user()
        response = self.client.post("/api/auth/login/", {"email": "alice@example.com", "password": "wrong-pass"},
                                    format="json")
        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.data["error"], "Invalid email or password.")

    def test_login_me_logout_flow(self):
        make_user()
        login = self.client.post("/api/auth/login/", {"email": "alice@example.com", "password": "S3cure-pass!"},
                                 format="json")
        self.assertEqual(login.status_code, 200)
        token = login.data["token"]
        # Only the hash is stored.
        self.assertFalse(AuthToken.objects.filter(key_hash=token).exists())

        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {token}")
        self.assertEqual(self.client.get("/api/auth/me/").data["email"], "alice@example.com")
        self.assertEqual(self.client.post("/api/auth/logout/").status_code, 204)
        self.assertEqual(self.client.get("/api/auth/me/").status_code, 401)

    def test_protected_endpoints_require_auth(self):
        for url in ["/api/auth/me/", "/api/connections/", "/api/chat/conversations/"]:
            self.assertEqual(self.client.get(url).status_code, 401, url)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer not-a-real-token")
        self.assertEqual(self.client.get("/api/connections/").status_code, 401)

    def test_authenticated_client_helper(self):
        user = make_user()
        self.assertEqual(client_for(user).get("/api/auth/me/").status_code, 200)


class PasswordResetTests(TestCase):
    def setUp(self):
        cache.clear()
        self.client = APIClient()
        self.user = make_user("alice@example.com")

    def request_code(self, email="alice@example.com"):
        mail.outbox.clear()
        response = self.client.post("/api/auth/password-reset/", {"email": email}, format="json")
        self.assertEqual(response.status_code, 200)
        return re.search(r"\b(\d{6})\b", mail.outbox[0].body).group(1) if mail.outbox else None

    def confirm(self, code, password="Brand-new-pass-1"):
        return self.client.post(
            "/api/auth/password-reset/confirm/",
            {"email": "alice@example.com", "code": code, "new_password": password},
            format="json",
        )

    def test_unknown_email_gets_same_response_and_no_email(self):
        self.assertIsNone(self.request_code("nobody@example.com"))
        self.assertFalse(PasswordResetCode.objects.exists())

    def test_code_is_emailed_and_only_its_hash_is_stored(self):
        code = self.request_code()
        self.assertEqual(mail.outbox[0].to, ["alice@example.com"])
        self.assertIn("DataFluent", mail.outbox[0].subject)
        self.assertNotEqual(PasswordResetCode.objects.get().code_hash, code)

    def test_valid_code_resets_password_signs_out_and_is_single_use(self):
        old_session = client_for(self.user)
        code = self.request_code()
        self.assertEqual(self.confirm(code).status_code, 200)

        self.assertEqual(old_session.get("/api/auth/me/").status_code, 401)
        login = self.client.post(
            "/api/auth/login/", {"email": "alice@example.com", "password": "Brand-new-pass-1"}, format="json"
        )
        self.assertEqual(login.status_code, 200)
        self.assertEqual(self.confirm(code).status_code, 400)  # already used

    def test_wrong_code_and_attempt_limit(self):
        code = self.request_code()
        wrong = "000000" if code != "000000" else "111111"
        for _ in range(5):
            self.assertEqual(self.confirm(wrong).status_code, 400)
        # Locked after 5 failures, even with the right code.
        self.assertEqual(self.confirm(code).status_code, 400)

    def test_expired_code_and_weak_password_rejected(self):
        code = self.request_code()
        self.assertEqual(self.confirm(code, password="123").status_code, 400)
        PasswordResetCode.objects.update(expires_at=timezone.now() - timedelta(minutes=1))
        self.assertEqual(self.confirm(code).status_code, 400)


class AccountTests(TestCase):
    def setUp(self):
        cache.clear()
        self.user = make_user("alice@example.com")
        self.client = APIClient()
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + issue_token(self.user, "Mozilla/5.0 (Windows NT 10.0) Chrome/130.0"))

    def test_update_profile(self):
        response = self.client.patch("/api/auth/me/", {
            "name": "Alice Khan", "role": "Shop Owner", "business_name": "Al-Shifa Medical Store",
            "industry": "Pharmacy", "staff_size": "1-10", "location": "Gulberg, Lahore", "email": "x@evil.com",
        }, format="json")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["business_name"], "Al-Shifa Medical Store")
        self.assertEqual(response.data["email"], "alice@example.com")  # email can't be changed here
        self.assertEqual(self.client.patch("/api/auth/me/", {"name": "  "}, format="json").status_code, 400)

    def test_change_password_signs_out_other_sessions(self):
        other = client_for(self.user)
        wrong = self.client.post("/api/auth/change-password/", {"current_password": "nope", "new_password": "Newer-pass-123"}, format="json")
        self.assertEqual(wrong.status_code, 400)
        ok = self.client.post("/api/auth/change-password/", {"current_password": "S3cure-pass!", "new_password": "Newer-pass-123"}, format="json")
        self.assertEqual(ok.status_code, 200)
        self.assertEqual(self.client.get("/api/auth/me/").status_code, 200)  # this session stays
        self.assertEqual(other.get("/api/auth/me/").status_code, 401)

    def test_sessions_list_and_revoke(self):
        other_token = issue_token(self.user, "Dart/3.11 (dart:io) Android")
        sessions = self.client.get("/api/auth/sessions/").data
        self.assertEqual(len(sessions), 2)
        current = next(s for s in sessions if s["current"])
        self.assertEqual(current["device"], "Chrome on Windows")
        other = next(s for s in sessions if not s["current"])
        self.assertEqual(other["device"], "DataFluent app on Android")
        self.assertEqual(self.client.delete(f"/api/auth/sessions/{current['_id']}/").status_code, 400)
        self.assertEqual(self.client.delete(f"/api/auth/sessions/{other['_id']}/").status_code, 204)
        other_client = APIClient()
        other_client.credentials(HTTP_AUTHORIZATION=f"Bearer {other_token}")
        self.assertEqual(other_client.get("/api/auth/me/").status_code, 401)

    def test_delete_account_requires_password_and_removes_data(self):
        self.client.post("/api/connections/", {
            "name": "x", "db_type": "mongodb", "host": "localhost", "port": 27017, "database_name": "x",
        }, format="json")
        self.assertEqual(self.client.delete("/api/auth/me/", {"password": "wrong"}, format="json").status_code, 400)
        self.assertEqual(self.client.delete("/api/auth/me/", {"password": "S3cure-pass!"}, format="json").status_code, 204)
        self.assertFalse(User.objects.filter(email="alice@example.com").exists())
        self.assertFalse(DatabaseConnection.objects.exists())

    def test_app_config_and_feedback(self):
        config = self.client.get("/api/app/config/").data
        self.assertEqual(set(config), {"version", "llm_model", "ai_configured", "support_email"})
        self.assertNotIn("key", str(config).lower().replace("ai_configured", ""))
        response = self.client.post("/api/app/feedback/", {"message": "Love the charts"}, format="json")
        self.assertEqual(response.status_code, 201)
        self.assertEqual(Feedback.objects.get().message, "Love the charts")
