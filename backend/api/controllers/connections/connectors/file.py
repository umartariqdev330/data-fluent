"""Uploaded CSV/Excel data, stored encrypted as an SQLite database and queried in memory.

Each query decrypts the file into a private in-memory database with query_only on, so nothing
can be written back; the stored file is never modified.
"""

import sqlite3
import time

from .sql_base import SqlConnector


class FileConnector(SqlConnector):
    dialect = "sqlite"
    default_schema = "main"
    driver_errors = (sqlite3.Error,)

    def _connect(self):
        from api.encrypted_files import uploads

        data = uploads.read(self.config.stored_file)
        if data is None:
            raise sqlite3.OperationalError("the uploaded file is no longer available; upload it again")
        conn = sqlite3.connect(":memory:", check_same_thread=False)
        conn.deserialize(data)
        deadline = time.monotonic() + self.config.query_timeout
        # Abort long-running queries (returning non-zero interrupts SQLite).
        conn.set_progress_handler(lambda: 1 if time.monotonic() > deadline else 0, 10_000)
        return conn

    def _prepare_session(self, cursor):
        cursor.execute("PRAGMA query_only = ON")

    def list_databases(self):
        return [self.config.database]

    def get_schema(self):
        tables = []
        with self._cursor() as cursor:
            names = _table_names(cursor)
            for name in names[: self.config.max_schema_tables]:
                cursor.execute(f"PRAGMA table_info({_quote(name)})")
                columns = [
                    {"name": col[1], "type": col[2] or "TEXT", "nullable": not col[3], "primary_key": bool(col[5])}
                    for col in cursor.fetchall()
                ]
                tables.append({"name": name, "columns": columns, "foreign_keys": []})
        return {"db_type": self.config.db_type, "dialect": self.dialect, "tables": tables, "total_items": len(names)}

    def row_counts(self):
        with self._cursor() as cursor:
            counts = {}
            for name in _table_names(cursor)[: self.config.max_schema_tables]:
                cursor.execute(f"SELECT COUNT(*) FROM {_quote(name)}")
                counts[name] = cursor.fetchone()[0]
            return counts


def _table_names(cursor):
    cursor.execute("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name")
    return [row[0] for row in cursor.fetchall()]


def _quote(name):
    return '"' + name.replace('"', '""') + '"'
