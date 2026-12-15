import json

from django.test import SimpleTestCase

from api.controllers.chatbot.query_validator import QueryValidationError, validate_mongo_query, validate_sql_query

TABLES = {"products", "categories", "sales.orders"}
MAX = 500


class SqlValidationTests(SimpleTestCase):
    def ok(self, sql, dialect="postgres"):
        return validate_sql_query(sql, dialect, TABLES, MAX)

    def rejected(self, sql, dialect="postgres"):
        with self.assertRaises(QueryValidationError, msg=sql):
            validate_sql_query(sql, dialect, TABLES, MAX)

    def test_accepts_select_and_keeps_small_limit(self):
        self.assertEqual(self.ok("SELECT name FROM products ORDER BY price DESC LIMIT 10"),
                         "SELECT name FROM products ORDER BY price DESC LIMIT 10")

    def test_adds_or_caps_limit(self):
        self.assertTrue(self.ok("SELECT * FROM products").endswith("LIMIT 501"))
        self.assertTrue(self.ok("SELECT * FROM products LIMIT 100000").endswith("LIMIT 501"))
        self.assertIn("TOP 10", self.ok("SELECT TOP 10 * FROM products", "tsql"))
        self.assertIn("TOP 501", self.ok("SELECT * FROM products", "tsql"))

    def test_accepts_joins_ctes_unions_and_schema_tables(self):
        self.ok("SELECT p.name, c.name FROM products p JOIN categories c ON c.id = p.category_id")
        self.ok("WITH top_p AS (SELECT * FROM products) SELECT * FROM top_p")
        self.ok("SELECT name FROM products UNION SELECT name FROM categories")
        self.ok("SELECT * FROM sales.orders", "tsql")

    def test_rejects_writes_and_ddl(self):
        for sql in [
            "DELETE FROM products",
            "UPDATE products SET price = 0",
            "INSERT INTO products (name) VALUES ('x')",
            "DROP TABLE products",
            "TRUNCATE TABLE products",
            "ALTER TABLE products ADD COLUMN x INT",
            "CREATE TABLE x (id INT)",
            "GRANT ALL ON products TO public",
            "SELECT * INTO backup FROM products",
            "SELECT * FROM products FOR UPDATE",
        ]:
            self.rejected(sql)

    def test_rejects_multiple_statements_and_injection(self):
        self.rejected("SELECT * FROM products; DROP TABLE products")
        self.rejected("SELECT 1; SELECT 2")

    def test_rejects_unknown_and_system_tables(self):
        self.rejected("SELECT * FROM users")
        self.rejected("SELECT * FROM information_schema.tables")
        self.rejected("SELECT * FROM pg_catalog.pg_user")
        self.rejected("SELECT * FROM otherdb.dbo.products", "tsql")
        self.rejected("SELECT * FROM mysql.user", "mysql")

    def test_rejects_dangerous_functions(self):
        self.rejected("SELECT pg_sleep(10) FROM products")
        self.rejected("SELECT SLEEP(10) FROM products", "mysql")
        self.rejected("SELECT pg_read_file('/etc/passwd') FROM products")
        self.rejected("SELECT * FROM generate_series(1, 10)")

    def test_rejects_garbage(self):
        self.rejected("this is not sql")
        self.rejected("EXEC xp_cmdshell 'dir'", "tsql")


class MongoValidationTests(SimpleTestCase):
    collections = {"products", "categories"}

    def ok(self, spec):
        return validate_mongo_query(json.dumps(spec), self.collections, MAX)

    def rejected(self, spec):
        with self.assertRaises(QueryValidationError, msg=str(spec)):
            validate_mongo_query(spec if isinstance(spec, str) else json.dumps(spec), self.collections, MAX)

    def test_find_limit_is_capped(self):
        self.assertEqual(self.ok({"collection": "products", "operation": "find", "limit": 10})["limit"], 10)
        self.assertEqual(self.ok({"collection": "products", "operation": "find", "limit": 99999})["limit"], 501)
        self.assertEqual(self.ok({"collection": "products", "operation": "find"})["limit"], 501)

    def test_aggregate_gets_limit_stage(self):
        spec = self.ok({"collection": "products", "operation": "aggregate",
                        "pipeline": [{"$group": {"_id": "$category", "n": {"$sum": 1}}}]})
        self.assertEqual(spec["pipeline"][-1], {"$limit": 501})

    def test_extended_json_is_parsed(self):
        spec = self.ok({"collection": "products", "operation": "find",
                        "filter": {"_id": {"$oid": "5f1d7f8e9b1e8a3a4c6d8e9f"}}})
        self.assertEqual(str(spec["filter"]["_id"]), "5f1d7f8e9b1e8a3a4c6d8e9f")

    def test_template_style_field_paths_are_repaired(self):
        spec = self.ok({"collection": "products", "operation": "aggregate",
                        "pipeline": [{"$group": {"_id": "${category}", "n": {"$sum": "${price}"}}}]})
        self.assertEqual(spec["pipeline"][0], {"$group": {"_id": "$category", "n": {"$sum": "$price"}}})

    def test_backslash_escaped_dollars_are_repaired(self):
        query = r'{"collection": "products", "operation": "aggregate", "pipeline": [{"$group": {"_id": "\$category"}}]}'
        spec = validate_mongo_query(query, self.collections, MAX)
        self.assertEqual(spec["pipeline"][0], {"$group": {"_id": "$category"}})
        # An escaped backslash before "$" is real data and stays as it is.
        spec = self.ok({"collection": "products", "operation": "find", "filter": {"name": "a\\$b"}})
        self.assertEqual(spec["filter"], {"name": "a\\$b"})

    def test_count_and_distinct_become_safe_pipelines(self):
        count = self.ok({"collection": "products", "operation": "count", "filter": {}, "limit": 0})
        self.assertEqual(count["operation"], "aggregate")
        self.assertEqual(count["pipeline"][:2], [{"$match": {}}, {"$count": "count"}])
        distinct = self.ok({"collection": "products", "operation": "distinct", "field": "category"})
        self.assertEqual(distinct["pipeline"][1], {"$group": {"_id": "$category"}})
        self.rejected({"collection": "products", "operation": "count", "filter": {"$where": "true"}})
        self.rejected({"collection": "products", "operation": "distinct"})
        self.rejected({"collection": "users", "operation": "count"})

    def test_rejects_writes_and_code_execution(self):
        base = {"collection": "products", "operation": "aggregate"}
        self.rejected({**base, "pipeline": [{"$out": "stolen"}]})
        self.rejected({**base, "pipeline": [{"$merge": {"into": "x"}}]})
        self.rejected({**base, "pipeline": [{"$match": {"$where": "sleep(1000)"}}]})
        self.rejected({**base, "pipeline": [{"$group": {"_id": {"$function": {"body": "x"}}}}]})
        self.rejected({**base, "pipeline": [{"$facet": {"a": [{"$out": "x"}]}}]})
        self.rejected({**base, "pipeline": [{"$lookup": {"from": "secrets", "as": "s"}}]})
        self.rejected({"collection": "products", "operation": "find", "filter": {"$where": "true"}})
        self.rejected({"collection": "products", "operation": "deleteMany"})
        self.rejected({"collection": "users", "operation": "find"})
        self.rejected("not json")
