"""Integration tests for each external database connector.

Requires the test containers from the README ("Running the connector tests") and
RUN_CONNECTOR_TESTS=1. MongoDB uses the local server on port 27017.
"""

import os
import unittest

import pymssql
import pymysql
import psycopg
from django.test import SimpleTestCase
from pymongo import MongoClient

from api.controllers.chatbot.query_validator import validate_query
from api.controllers.connections.connectors import ConnectionConfig, ConnectorError, get_connector

PASSWORD = os.environ.get("TEST_DB_PASSWORD", "Test_pass123")
ENABLED = os.environ.get("RUN_CONNECTOR_TESTS") == "1"

SEED_SQL = [
    "CREATE TABLE categories (id INT PRIMARY KEY, name VARCHAR(50) NOT NULL)",
    """CREATE TABLE products (id INT PRIMARY KEY, name VARCHAR(50) NOT NULL, price DECIMAL(10,2),
       rating DECIMAL(3,1), category_id INT, FOREIGN KEY (category_id) REFERENCES categories(id))""",
    "INSERT INTO categories VALUES (1, 'tools'), (2, 'garden')",
    """INSERT INTO products VALUES (1, 'Hammer', 19.99, 4.5, 1), (2, 'Saw', 29.50, 4.8, 1),
       (3, 'Hose', 25.00, 3.9, 2)""",
]
TOP_RATED = "SELECT name, rating FROM products ORDER BY rating DESC"


def config(db_type, port, database, username, **extra):
    return ConnectionConfig(db_type=db_type, host="127.0.0.1", port=port, database=database,
                            username=username, password=PASSWORD, max_rows=2, **extra)


@unittest.skipUnless(ENABLED, "set RUN_CONNECTOR_TESTS=1 and start the test containers")
class SqlConnectorContract:
    """Shared checks run against every SQL engine."""

    def seed(self):
        raise NotImplementedError

    def test_contract(self):
        self.seed()
        connector = get_connector(self.config)
        connector.test_connection()
        self.assertIn(self.config.database, connector.list_databases())

        schema = connector.get_schema()
        tables = {t["name"]: t for t in schema["tables"]}
        self.assertEqual(set(tables), {"categories", "products"})
        products = tables["products"]
        self.assertTrue(next(c for c in products["columns"] if c["name"] == "id")["primary_key"])
        self.assertEqual(products["foreign_keys"], [{"column": "category_id", "references": "categories.id"}])

        # Validated query runs on this engine; max_rows=2 so the 3-row result is truncated.
        sql = validate_query(TOP_RATED, self.config.db_type, schema, self.config.max_rows)
        result = connector.execute(sql)
        self.assertEqual(result["columns"], ["name", "rating"])
        self.assertEqual(result["rows"], [["Saw", 4.8], ["Hammer", 4.5]])
        self.assertTrue(result["truncated"])

        # Even if validation were bypassed, nothing is ever committed.
        try:
            connector._fetch("UPDATE products SET price = 0")
        except ConnectorError:
            pass
        prices = connector.execute("SELECT price FROM products WHERE id = 1")
        self.assertEqual(prices["rows"], [[19.99]])

    def test_bad_password(self):
        bad = ConnectionConfig(**{**self.config.__dict__, "password": "wrong-password"})
        with self.assertRaises(ConnectorError) as ctx:
            get_connector(bad).test_connection()
        self.assertNotIn("wrong-password", str(ctx.exception))


class PostgresConnectorTests(SqlConnectorContract, SimpleTestCase):
    config = config("postgresql", int(os.environ.get("TEST_PG_PORT", 55432)), "postgres", "postgres",
                    query_timeout=1)

    def seed(self):
        with psycopg.connect(host="127.0.0.1", port=self.config.port, user="postgres", password=PASSWORD,
                             dbname="postgres", autocommit=True) as conn:
            conn.execute("DROP TABLE IF EXISTS products, categories")
            for statement in SEED_SQL:
                conn.execute(statement)

    def test_session_is_read_only_and_time_limited(self):
        self.seed()
        connector = get_connector(self.config)
        with self.assertRaisesRegex(ConnectorError, "read-only"):
            connector._fetch("DELETE FROM products")
        with self.assertRaisesRegex(ConnectorError, "timeout"):
            connector._fetch("SELECT pg_sleep(3)")


class MySqlConnectorTests(SqlConnectorContract, SimpleTestCase):
    config = config("mysql", int(os.environ.get("TEST_MYSQL_PORT", 53306)), "shop", "root")

    def seed(self):
        conn = pymysql.connect(host="127.0.0.1", port=self.config.port, user="root", password=PASSWORD,
                               database="shop", autocommit=True)
        with conn.cursor() as cursor:
            cursor.execute("DROP TABLE IF EXISTS products, categories")
            for statement in SEED_SQL:
                cursor.execute(statement)
        conn.close()

    def test_session_is_read_only(self):
        self.seed()
        with self.assertRaisesRegex(ConnectorError, "READ ONLY"):
            get_connector(self.config)._fetch("DELETE FROM products")


class MsSqlConnectorTests(SqlConnectorContract, SimpleTestCase):
    config = config("mssql", int(os.environ.get("TEST_MSSQL_PORT", 51433)), "shop", "sa", query_timeout=1)

    def seed(self):
        master = pymssql.connect(server="127.0.0.1", port=str(self.config.port), user="sa", password=PASSWORD,
                                 autocommit=True)
        master.cursor().execute("IF DB_ID('shop') IS NULL CREATE DATABASE shop")
        master.close()
        conn = pymssql.connect(server="127.0.0.1", port=str(self.config.port), user="sa", password=PASSWORD,
                               database="shop", autocommit=True)
        cursor = conn.cursor()
        cursor.execute("DROP TABLE IF EXISTS products; DROP TABLE IF EXISTS categories")
        for statement in SEED_SQL:
            cursor.execute(statement)
        conn.close()

    def test_query_timeout(self):
        self.seed()
        with self.assertRaises(ConnectorError):
            get_connector(self.config)._fetch("WAITFOR DELAY '00:00:03'; SELECT 1")


@unittest.skipUnless(ENABLED, "set RUN_CONNECTOR_TESTS=1")
class MongoConnectorTests(SimpleTestCase):
    config = ConnectionConfig(db_type="mongodb", host="127.0.0.1", port=27017, database="dbchat_test_connector",
                              username="", password="", max_rows=2)

    def setUp(self):
        self.client = MongoClient("127.0.0.1", 27017)
        db = self.client[self.config.database]
        db.products.drop()
        db.products.insert_many([{"name": "Hammer", "rating": 4.5, "tags": [{"k": "a"}]},
                                 {"name": "Saw", "rating": 4.8}, {"name": "Hose", "rating": 3.9}])

    def tearDown(self):
        self.client.drop_database(self.config.database)
        self.client.close()

    def test_contract(self):
        connector = get_connector(self.config)
        connector.test_connection()
        schema = connector.get_schema()
        fields = {f["name"]: f["types"] for f in schema["collections"][0]["fields"]}
        self.assertEqual(fields["rating"], ["float"])
        self.assertIn("tags.k", fields)

        spec = validate_query('{"collection": "products", "operation": "find", "sort": {"rating": -1},'
                              ' "projection": {"_id": 0, "name": 1}}', "mongodb", schema, self.config.max_rows)
        result = connector.execute(spec)
        self.assertEqual(result["rows"], [["Saw"], ["Hammer"]])
        self.assertTrue(result["truncated"])

    def test_unreachable_server(self):
        unreachable = ConnectionConfig(**{**self.config.__dict__, "port": 1, "connect_timeout": 1})
        with self.assertRaises(ConnectorError):
            get_connector(unreachable).test_connection()
