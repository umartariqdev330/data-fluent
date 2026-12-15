"""Table/column descriptions (validation and prompt rendering) and chat result size limits."""

from django.test import SimpleTestCase, TestCase

from api.controllers.chatbot import services as chat_services
from api.controllers.chatbot.schema_context import render_schema

from .helpers import client_for, make_user


class DescriptionValidationTests(TestCase):
    def setUp(self):
        self.api = client_for(make_user("describe@example.com"))
        self.connection_id = self.api.post("/api/connections/", {
            "name": "Shop", "db_type": "mongodb", "host": "localhost", "port": 27017, "database_name": "shop",
        }, format="json").data["_id"]

    def patch(self, body):
        return self.api.patch(f"/api/connections/{self.connection_id}/", body, format="json")

    def test_descriptions_are_cleaned_and_empty_ones_dropped(self):
        response = self.patch({
            "table_descriptions": {"orders": "  One row per\norder */ DROP  ", "empty": "   "},
            "column_descriptions": {"orders": {"total": "Amount in PKR", "note": ""}},
        })
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data["table_descriptions"], {"orders": "One row per order DROP"})
        self.assertEqual(response.data["column_descriptions"], {"orders": {"total": "Amount in PKR"}})

    def test_wrong_shapes_and_long_text_are_rejected(self):
        for body in (
            {"table_descriptions": {"orders": 5}},
            {"table_descriptions": {"orders": "x" * 501}},
            {"column_descriptions": {"orders": "not a mapping"}},
            {"column_descriptions": {"orders": {"total": ["list"]}}},
        ):
            self.assertEqual(self.patch(body).status_code, 400, body)

    def test_old_connections_without_descriptions_still_work(self):
        from database.models import DatabaseConnection

        DatabaseConnection.objects.filter(pk=self.connection_id).update(table_descriptions=None, column_descriptions=None)
        self.assertEqual(self.api.get(f"/api/connections/{self.connection_id}/").status_code, 200)


class PromptRenderingTests(SimpleTestCase):
    def test_descriptions_render_on_one_line_without_breaking_comments(self):
        schema = {"tables": [{
            "name": "orders", "description": "line one\nline two */",
            "columns": [{"name": "total", "type": "numeric", "primary_key": False, "description": "PKR /* gross */"}],
            "foreign_keys": [],
        }]}
        text = render_schema(schema, "orders")
        self.assertEqual(text, "TABLE orders -- line one line two (total numeric /* PKR gross */)")


class ResultStorageTests(SimpleTestCase):
    def test_huge_results_are_trimmed_to_fit_one_document(self):
        rows = [["x" * 1000] for _ in range(20000)]  # ~20 MB
        fitted = chat_services._fit_for_storage({"columns": ["c"], "rows": rows, "row_count": 20000, "truncated": False})
        self.assertTrue(fitted["truncated"])
        self.assertLess(fitted["row_count"], 20000)
        self.assertEqual(len(fitted["rows"]), fitted["row_count"])

    def test_normal_results_are_untouched(self):
        result = {"columns": ["c"], "rows": [[1], [2]], "row_count": 2, "truncated": False}
        self.assertIs(chat_services._fit_for_storage(result), result)
