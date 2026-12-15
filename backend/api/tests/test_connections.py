from django.test import TestCase, override_settings

from api.controllers.connections.security import decrypt_secret, ensure_host_allowed
from api.errors import AppError
from database.models import DatabaseConnection

from .helpers import client_for, make_user

CONNECTION = {
    "name": "Local Mongo",
    "db_type": "mongodb",
    "host": "localhost",
    "port": 27017,
    "database_name": "dbchat_test_shop",
    "username": "reader",
    "password": "p@ss-w0rd",
}


class ConnectionApiTests(TestCase):
    def setUp(self):
        self.alice = make_user("alice@example.com")
        self.bob = make_user("bob@example.com")
        self.api = client_for(self.alice)

    def create(self, client=None, **overrides):
        return (client or self.api).post("/api/connections/", {**CONNECTION, **overrides}, format="json")

    def test_create_encrypts_password_and_never_returns_it(self):
        response = self.create()
        self.assertEqual(response.status_code, 201)
        self.assertNotIn("password", response.data)
        self.assertTrue(response.data["has_password"])

        stored = DatabaseConnection.objects.get()
        self.assertNotIn("p@ss-w0rd", stored.encrypted_password)
        self.assertEqual(decrypt_secret(stored.encrypted_password), "p@ss-w0rd")

    def test_validation_errors(self):
        bad_host = self.create(host="mongodb://user:pw@evil/x")
        bad_port = self.create(port=70000)
        bad_type = self.create(db_type="oracle")
        for response in (bad_host, bad_port, bad_type):
            self.assertEqual(response.status_code, 400)
            self.assertEqual(response.data["error"], "Validation failed.")

    def test_update_keeps_password_when_blank(self):
        conn_id = self.create().data["_id"]
        response = self.api.patch(f"/api/connections/{conn_id}/", {"name": "Renamed", "password": ""}, format="json")
        self.assertEqual(response.data["name"], "Renamed")
        self.assertEqual(decrypt_secret(DatabaseConnection.objects.get().encrypted_password), "p@ss-w0rd")

    def test_users_cannot_see_or_change_each_others_connections(self):
        conn_id = self.create().data["_id"]
        bob = client_for(self.bob)
        self.assertEqual(bob.get("/api/connections/").data, [])
        self.assertEqual(bob.get(f"/api/connections/{conn_id}/").status_code, 404)
        self.assertEqual(bob.patch(f"/api/connections/{conn_id}/", {"name": "x"}, format="json").status_code, 404)
        self.assertEqual(bob.delete(f"/api/connections/{conn_id}/").status_code, 404)
        self.assertEqual(bob.post(f"/api/connections/{conn_id}/test/").status_code, 404)
        self.assertEqual(bob.get(f"/api/connections/{conn_id}/schema/").status_code, 404)
        self.assertEqual(DatabaseConnection.objects.count(), 1)

    def test_invalid_id_returns_404(self):
        self.assertEqual(self.api.get("/api/connections/not-an-id/").status_code, 404)

    def test_delete(self):
        conn_id = self.create().data["_id"]
        self.assertEqual(self.api.delete(f"/api/connections/{conn_id}/").status_code, 204)
        self.assertEqual(DatabaseConnection.objects.count(), 0)

    @override_settings(ALLOW_PRIVATE_DB_HOSTS=True)
    def test_test_connection_reports_failure_without_leaking_password(self):
        # Nothing listens on port 1; the test must fail gracefully.
        response = self.api.post("/api/connections/test/", {**CONNECTION, "db_type": "postgresql", "port": 1},
                                 format="json")
        self.assertEqual(response.status_code, 200)
        self.assertFalse(response.data["ok"])
        self.assertNotIn("p@ss-w0rd", response.data["message"])


class HostSafetyTests(TestCase):
    def test_metadata_address_always_blocked(self):
        with override_settings(ALLOW_PRIVATE_DB_HOSTS=True):
            with self.assertRaises(AppError):
                ensure_host_allowed("169.254.169.254")

    @override_settings(ALLOW_PRIVATE_DB_HOSTS=False)
    def test_private_hosts_blocked_unless_allowed(self):
        for host in ("127.0.0.1", "localhost", "10.0.0.5", "192.168.1.10"):
            with self.assertRaises(AppError, msg=host):
                ensure_host_allowed(host)

    @override_settings(ALLOW_PRIVATE_DB_HOSTS=True)
    def test_private_hosts_allowed_in_dev(self):
        ensure_host_allowed("127.0.0.1")
