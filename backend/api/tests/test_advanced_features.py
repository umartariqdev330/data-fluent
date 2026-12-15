import json
import os
from unittest.mock import patch
from django.core.cache import cache
from django.test import TestCase, override_settings
from rest_framework import status

from api.controllers.chatbot.query_validator import QueryValidationError, validate_query
from api.controllers.connections.security import ensure_host_allowed, validate_port
from api.errors import AppError
from database.models import (
    AuditLog,
    DatabaseConnection,
    DatabaseType,
    ExecutionStatus,
    ImportedSchema,
    ReportExecution,
    SavedQuery,
    ScheduledReport,
)

from .helpers import client_for, fake_llm_response, make_user


class SecurityAndIsolationTests(TestCase):
    def setUp(self):
        cache.clear()
        self.alice = make_user("alice_sec@example.com")
        self.bob = make_user("bob_sec@example.com")
        self.alice_client = client_for(self.alice)
        self.bob_client = client_for(self.bob)

    def test_port_validation(self):
        self.assertEqual(validate_port(3306), 3306)
        self.assertEqual(validate_port("5432"), 5432)
        with self.assertRaises(AppError):
            validate_port(0)
        with self.assertRaises(AppError):
            validate_port(70000)
        with self.assertRaises(AppError):
            validate_port("invalid")

    @override_settings(ALLOW_PRIVATE_DB_HOSTS=False)
    def test_ssrf_blocking(self):
        with self.assertRaises(AppError):
            ensure_host_allowed("169.254.169.254")
        with self.assertRaises(AppError):
            ensure_host_allowed("metadata.google.internal")

    def test_malicious_sql_rejection(self):
        schema = {"dialect": "postgres", "tables": [{"name": "users", "columns": [{"name": "id"}]}]}
        unsafe_queries = [
            "DROP TABLE users;",
            "DELETE FROM users;",
            "UPDATE users SET id = 1;",
            "INSERT INTO users VALUES (1);",
            "SELECT * FROM information_schema.tables;",
            "SELECT * FROM pg_catalog.pg_tables;",
            "SELECT pg_sleep(10);",
            "SELECT * FROM users INTO OUTFILE '/tmp/dump';",
        ]
        for query in unsafe_queries:
            with self.assertRaises(QueryValidationError, msg=f"Should reject: {query}"):
                validate_query(query, DatabaseType.POSTGRESQL, schema, 100)

    def test_malicious_mongo_rejection(self):
        schema = {"collections": [{"name": "items", "columns": []}]}
        unsafe_mongo = [
            json.dumps({"collection": "items", "operation": "find", "filter": {"$where": "sleep(5000)"}}),
            json.dumps({"collection": "items", "operation": "aggregate", "pipeline": [{"$out": "new_coll"}]}),
            json.dumps({"collection": "items", "operation": "aggregate", "pipeline": [{"$merge": "target"}]}),
        ]
        for q in unsafe_mongo:
            with self.assertRaises(QueryValidationError, msg=f"Should reject: {q}"):
                validate_query(q, DatabaseType.MONGODB, schema, 100)

    def test_user_isolation_connections_and_audit(self):
        conn_res = self.alice_client.post("/api/connections/", {
            "name": "Alice DB",
            "db_type": "mysql",
            "host": "db.example.com",
            "port": 3306,
            "database_name": "shop",
            "username": "alice",
            "password": "secret_password",
        }, format="json")
        self.assertEqual(conn_res.status_code, status.HTTP_201_CREATED)
        conn_id = conn_res.data["_id"]

        # Password must not be returned in API response
        self.assertNotIn("secret_password", json.dumps(conn_res.data))
        self.assertNotIn("password", conn_res.data)

        # Bob cannot read Alice's connection
        bob_get = self.bob_client.get(f"/api/connections/{conn_id}/")
        self.assertEqual(bob_get.status_code, status.HTTP_404_NOT_FOUND)

        # Bob cannot delete Alice's connection
        bob_del = self.bob_client.delete(f"/api/connections/{conn_id}/")
        self.assertEqual(bob_del.status_code, status.HTTP_404_NOT_FOUND)


class SchemaDashboardTests(TestCase):
    def setUp(self):
        cache.clear()
        self.user = make_user("dash@example.com")
        self.client = client_for(self.user)

    def test_dashboard_overview_empty(self):
        res = self.client.get("/api/dashboard/overview/")
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        self.assertEqual(res.data["connections_count"], 0)
        self.assertEqual(res.data["total_tables"], 0)


class ScheduledReportsTests(TestCase):
    def setUp(self):
        cache.clear()
        self.user = make_user("reporter@example.com")
        self.client = client_for(self.user)

    @patch(
        "api.controllers.connections.services.get_schema",
        return_value={"dialect": "postgres", "tables": [{"name": "sales", "columns": [{"name": "id"}]}]},
    )
    def test_scheduled_report_crud_and_toggle(self, _schema):
        connection = DatabaseConnection.objects.create(
            user=self.user, name="Sales DB", db_type="postgresql", host="db.example.com", port=5432,
            database_name="sales",
        )
        missing_db = self.client.post("/api/reports/", {"name": "x", "query": "SELECT 1"}, format="json")
        self.assertEqual(missing_db.status_code, status.HTTP_400_BAD_REQUEST)

        res = self.client.post("/api/reports/", {
            "connection_id": str(connection.pk),
            "name": "Daily Sales Audit",
            "query": "SELECT * FROM sales LIMIT 50;",
            "frequency": "daily",
            "execution_time": "08:30",
            "output_format": "csv",
        }, format="json")
        self.assertEqual(res.status_code, status.HTTP_201_CREATED)
        rep_id = res.data["_id"]
        self.assertTrue(res.data["is_enabled"])

        # Toggle report (pause)
        toggle_res = self.client.post(f"/api/reports/{rep_id}/toggle/")
        self.assertEqual(toggle_res.status_code, status.HTTP_200_OK)
        self.assertFalse(toggle_res.data["is_enabled"])

        # List reports
        list_res = self.client.get("/api/reports/")
        self.assertEqual(list_res.status_code, status.HTTP_200_OK)
        self.assertEqual(len(list_res.data), 1)

        # Delete report
        del_res = self.client.delete(f"/api/reports/{rep_id}/")
        self.assertEqual(del_res.status_code, status.HTTP_204_NO_CONTENT)
