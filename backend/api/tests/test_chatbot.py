"""End-to-end chatbot tests against a real MongoDB (the local server) with the LLM mocked.

These verify that the generated query runs against the selected database, that results reach
the user, and that no record value is ever included in what is sent to the LLM.
"""

import io
import json
from types import SimpleNamespace
from unittest.mock import patch

from django.core.cache import cache
from django.test import TestCase, override_settings
from openpyxl import load_workbook
from pymongo import MongoClient

from database.models import Conversation

from .helpers import client_for, fake_llm_response, make_user

EXTERNAL_DB = "dbchat_test_shop"
SECRET_VALUE = "Zephyr-Secret-Widget"
CALL_MODEL = "api.controllers.chatbot.llm._call_model"


@override_settings(ALLOW_PRIVATE_DB_HOSTS=True, OPENAI_API_KEY="test-key")
class ChatbotFlowTests(TestCase):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.mongo = MongoClient("localhost", 27017)
        db = cls.mongo[EXTERNAL_DB]
        db.products.drop()
        db.products.insert_many([
            {"name": SECRET_VALUE, "price": 987.65, "rating": 4.9, "category": "tools"},
            {"name": "Plain Widget", "price": 10.0, "rating": 3.1, "category": "tools"},
            {"name": "Garden Hose", "price": 25.5, "rating": 4.2, "category": "garden"},
        ])

    @classmethod
    def tearDownClass(cls):
        cls.mongo.drop_database(EXTERNAL_DB)
        cls.mongo.close()
        super().tearDownClass()

    def setUp(self):
        cache.clear()
        self.alice = make_user("alice@example.com")
        self.api = client_for(self.alice)
        self.connection_id = self.api.post("/api/connections/", {
            "name": "Shop", "db_type": "mongodb", "host": "localhost", "port": 27017,
            "database_name": EXTERNAL_DB,
        }, format="json").data["_id"]

    def ask(self, message, conversation_id=None, client=None):
        return (client or self.api).post("/api/chat/messages/", {
            "connection_id": self.connection_id, "conversation_id": conversation_id, "message": message,
        }, format="json")

    def test_question_runs_query_and_results_never_reach_llm(self):
        top_products = json.dumps({"collection": "products", "operation": "find",
                                   "sort": {"rating": -1}, "limit": 2, "projection": {"_id": 0}})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=top_products)) as llm:
            first = self.ask("Show me the top 2 best rated products")
            second = self.ask("And the cheapest one?", first.data["conversation"]["_id"])

        reply = first.data["reply"]
        self.assertEqual(reply["status"], "ok", reply)
        self.assertEqual(reply["result"]["columns"], ["name", "price", "rating", "category"])
        self.assertEqual(reply["result"]["rows"][0][0], SECRET_VALUE)
        self.assertEqual(reply["result"]["row_count"], 2)
        self.assertEqual(second.data["reply"]["status"], "ok")

        # The schema (field names/types) was sent; record values never were - on either turn.
        sent = json.dumps([call.args for call in llm.call_args_list])
        self.assertIn("COLLECTION products", sent)
        self.assertIn("rating:float", sent)
        for value in (SECRET_VALUE, "987.65", "Garden Hose"):
            self.assertNotIn(value, sent)
        # The follow-up turn carries the earlier question and query, not its results.
        history = llm.call_args_list[1].args[1]
        self.assertEqual(history[0]["content"], "Show me the top 2 best rated products")
        self.assertIn("Query used", history[1]["content"])

    def test_answers_include_visuals_and_rule_based_insights_by_default(self):
        query = json.dumps({"collection": "products", "operation": "find", "projection": {"_id": 0}})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=query)) as llm:
            reply = self.ask("All products").data["reply"]
        self.assertEqual(llm.call_count, 1)  # no insights call unless the user opts in
        self.assertEqual(reply["insights"]["source"], "rules")
        self.assertTrue(reply["insights"]["key_findings"])
        self.assertTrue(1 <= len(reply["visuals"]) <= 3)
        self.assertIn(reply["visuals"][0]["type"], {"bar", "line", "pie", "kpi"})

    def test_opt_in_ai_insights_get_statistics_only(self):
        query = json.dumps({"collection": "products", "operation": "find", "projection": {"_id": 0}})
        insights = SimpleNamespace(status="completed", output=[], output_text=json.dumps({
            "summary": "Three products.", "key_findings": [{"title": "Wide price range", "detail": "Prices vary a lot."}], "recommended_actions": ["Review pricing."],
        }))
        with patch(CALL_MODEL, side_effect=[fake_llm_response(query=query), insights]) as llm:
            reply = self.api.post("/api/chat/messages/", {
                "connection_id": self.connection_id, "message": "All products", "ai_insights": True,
            }, format="json").data["reply"]
        self.assertEqual(reply["insights"]["source"], "ai")
        self.assertEqual(reply["insights"]["recommended_actions"], ["Review pricing."])
        sent = llm.call_args_list[1].args[1][0]["content"]
        self.assertIn('"row_count": 3', sent)
        self.assertNotIn(SECRET_VALUE, sent)  # names are never sent, only their distinct count
        self.assertNotIn("Garden Hose", sent)

    def test_excel_export(self):
        query = json.dumps({"collection": "products", "operation": "find", "projection": {"_id": 0}})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=query)):
            reply = self.ask("All products").data["reply"]
        response = self.api.get(f"/api/chat/messages/{reply['_id']}/export/")
        self.assertEqual(response.status_code, 200)
        self.assertIn("datafluent-report-", response["Content-Disposition"])
        workbook = load_workbook(io.BytesIO(response.content))
        self.assertEqual(workbook.sheetnames, ["Report", "Data", "Chart data"])
        self.assertEqual(workbook["Report"]["C2"].value, "DataFluent Data Report")
        self.assertEqual([c.value for c in workbook["Data"][1]], ["name", "price", "rating", "category"])
        self.assertEqual(workbook["Data"].max_row, 4)

        bob = client_for(make_user("bob@example.com"))
        self.assertEqual(bob.get(f"/api/chat/messages/{reply['_id']}/export/").status_code, 404)

    def test_count_query(self):
        # The exact shape the model produced for "Count the total number of records in ...".
        count = json.dumps({"collection": "products", "operation": "count", "filter": {}, "projection": {}, "sort": {}, "limit": 0})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=count)):
            reply = self.ask("Count the total number of records in products").data["reply"]
        self.assertEqual(reply["status"], "ok", reply)
        self.assertEqual(reply["result"]["rows"], [[3]])

    def test_aggregate_query(self):
        pipeline = json.dumps({"collection": "products", "operation": "aggregate", "pipeline": [
            {"$group": {"_id": "$category", "count": {"$sum": 1}}}, {"$sort": {"_id": 1}}]})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=pipeline)):
            reply = self.ask("How many products per category?").data["reply"]
        self.assertEqual(reply["result"]["rows"], [["garden", 1], ["tools", 2]])

    def test_ambiguous_question_asks_for_clarification(self):
        clarify = fake_llm_response(action="clarify", clarification="Best by rating or by price?")
        with patch(CALL_MODEL, return_value=clarify):
            reply = self.ask("Show me the best products").data["reply"]
        self.assertEqual(reply["status"], "clarification")
        self.assertEqual(reply["content"], "Best by rating or by price?")
        self.assertIsNone(reply["result"])

    def test_unsafe_generated_query_is_not_executed(self):
        unsafe = json.dumps({"collection": "products", "operation": "aggregate", "pipeline": [{"$out": "stolen"}]})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=unsafe)) as llm:
            reply = self.ask("Copy all products").data["reply"]
        self.assertEqual(reply["status"], "error")
        self.assertIn("couldn't write a safe query", reply["content"])
        self.assertIn("$out is not allowed", reply["content"])
        self.assertNotIn("stolen", self.mongo[EXTERNAL_DB].list_collection_names())
        # The model got one more try, told why the first query was rejected.
        self.assertEqual(llm.call_count, 2)
        self.assertIn("That query was rejected", llm.call_args_list[1].args[1][-1]["content"])

    def test_a_failed_query_is_retried_and_can_succeed(self):
        bad = json.dumps({"collection": "products", "operation": "aggregate", "pipeline": [{"$out": "x"}]})
        good = json.dumps({"collection": "products", "operation": "find", "projection": {"_id": 0, "name": 1}})
        with patch(CALL_MODEL, side_effect=[fake_llm_response(query=bad), fake_llm_response(query=good)]):
            reply = self.ask("List product names").data["reply"]
        self.assertEqual(reply["status"], "ok", reply)
        self.assertEqual(reply["result"]["row_count"], 3)

    def test_database_error_retry_never_quotes_values(self):
        from api.controllers.chatbot.services import _without_quoted_values

        message = 'invalid input syntax for type integer: "Zephyr-Secret-Widget"'
        self.assertNotIn(SECRET_VALUE, _without_quoted_values(message))

    def test_query_failure_is_reported(self):
        bad = json.dumps({"collection": "products", "operation": "find", "filter": {"price": {"$badOp": 1}}})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=bad)):
            reply = self.ask("Weird question").data["reply"]
        self.assertEqual(reply["status"], "error")
        self.assertIn("The database couldn't run the query", reply["content"])
        self.assertIn("Database error", reply["content"])  # the technical detail is still there

    @override_settings(OPENAI_API_KEY="")
    def test_missing_llm_key_is_reported(self):
        reply = self.ask("Anything").data["reply"]
        self.assertEqual(reply["status"], "error")
        self.assertIn("not configured", reply["content"])

    def test_history_and_isolation(self):
        clarify = fake_llm_response(action="clarify", clarification="Which period?")
        with patch(CALL_MODEL, return_value=clarify):
            conversation_id = self.ask("Sales trend").data["conversation"]["_id"]

        history = self.api.get("/api/chat/conversations/").data
        self.assertEqual([c["_id"] for c in history], [conversation_id])
        detail = self.api.get(f"/api/chat/conversations/{conversation_id}/").data
        self.assertEqual([m["role"] for m in detail["messages"]], ["user", "assistant"])

        bob = client_for(make_user("bob@example.com"))
        self.assertEqual(bob.get("/api/chat/conversations/").data, [])
        self.assertEqual(bob.get(f"/api/chat/conversations/{conversation_id}/").status_code, 404)
        self.assertEqual(bob.delete(f"/api/chat/conversations/{conversation_id}/").status_code, 404)
        # Bob cannot query through Alice's connection.
        self.assertEqual(self.ask("x", client=bob).status_code, 404)

        self.assertEqual(self.api.delete(f"/api/chat/conversations/{conversation_id}/").status_code, 204)
        self.assertFalse(Conversation.objects.exists())

    def test_schema_and_databases_endpoints(self):
        schema = self.api.get(f"/api/connections/{self.connection_id}/schema/").data
        fields = {f["name"] for f in schema["collections"][0]["fields"]}
        self.assertEqual(fields, {"_id", "name", "price", "rating", "category"})
        self.assertNotIn(SECRET_VALUE, json.dumps(schema))
        databases = self.api.get(f"/api/connections/{self.connection_id}/databases/").data["databases"]
        self.assertIn(EXTERNAL_DB, databases)


@override_settings(ALLOW_PRIVATE_DB_HOSTS=True, OPENAI_API_KEY="test-key")
class TableSelectionTests(TestCase):
    """Users can limit the app to chosen tables and tune how much schema is read."""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.mongo = MongoClient("localhost", 27017)
        db = cls.mongo[EXTERNAL_DB]
        for name in ("customers", "orders", "secrets"):
            db[name].drop()
            db[name].insert_one({"name": f"{name}-row", "amount": 1})

    @classmethod
    def tearDownClass(cls):
        cls.mongo.drop_database(EXTERNAL_DB)
        cls.mongo.close()
        super().tearDownClass()

    def setUp(self):
        cache.clear()
        self.api = client_for(make_user("alice@example.com"))
        self.conn = self.api.post("/api/connections/", {
            "name": "Shop", "db_type": "mongodb", "host": "localhost", "port": 27017, "database_name": EXTERNAL_DB,
        }, format="json").data
        self.url = f"/api/connections/{self.conn['_id']}/"

    def schema(self):
        return self.api.get(self.url + "schema/").data

    def test_defaults_use_every_table(self):
        self.assertEqual(self.conn["allowed_tables"], [])
        self.assertEqual((self.conn["max_schema_tables"], self.conn["max_prompt_tables"], self.conn["sample_size"]), (200, 40, 50))
        schema = self.schema()
        self.assertTrue(schema["all_selected"])
        self.assertTrue(all(c["selected"] for c in schema["collections"]))

    def test_selection_limits_what_the_ai_sees_and_what_can_run(self):
        self.api.post(self.url + "test/")
        response = self.api.patch(self.url, {"allowed_tables": ["orders", "customers", "orders"]}, format="json")
        self.assertEqual(response.data["allowed_tables"], ["orders", "customers"])
        self.assertTrue(response.data["last_test_ok"])  # changing tables keeps the test status

        selected = {c["name"]: c["selected"] for c in self.schema()["collections"]}
        self.assertEqual(selected, {"customers": True, "orders": True, "secrets": False})

        sneaky = json.dumps({"collection": "secrets", "operation": "find"})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=sneaky)) as llm:
            reply = self.api.post("/api/chat/messages/", {
                "connection_id": self.conn["_id"], "message": "show secrets",
            }, format="json").data["reply"]
        self.assertEqual(reply["status"], "error")
        self.assertIn("disallowed collection", reply["content"])
        prompt = llm.call_args.args[0]
        self.assertIn("COLLECTION orders", prompt)
        self.assertNotIn("secrets", prompt)

    def test_schema_limit_and_selected_tables_beyond_it(self):
        self.api.patch(self.url, {"max_schema_tables": 1}, format="json")
        schema = self.schema()
        self.assertEqual([c["name"] for c in schema["collections"]], ["customers"])
        self.assertEqual(schema["total_items"], 3)
        # A selected table is always read, even past the limit.
        self.api.patch(self.url, {"allowed_tables": ["secrets"]}, format="json")
        self.assertIn("secrets", [c["name"] for c in self.schema()["collections"]])

    def test_prompt_limit_is_applied(self):
        self.api.patch(self.url, {"max_prompt_tables": 1}, format="json")
        query = json.dumps({"collection": "orders", "operation": "find"})
        with patch(CALL_MODEL, return_value=fake_llm_response(query=query)) as llm:
            self.api.post("/api/chat/messages/", {"connection_id": self.conn["_id"], "message": "orders amount"}, format="json")
        self.assertEqual(llm.call_args.args[0].count("COLLECTION "), 1)
        self.assertIn("COLLECTION orders", llm.call_args.args[0])

    def test_limits_are_validated(self):
        for field, value in [("max_schema_tables", 0), ("max_schema_tables", 5000), ("max_prompt_tables", 500), ("sample_size", 1)]:
            response = self.api.patch(self.url, {field: value}, format="json")
            self.assertEqual(response.status_code, 400, field)
