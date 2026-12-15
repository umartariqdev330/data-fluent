"""Common behaviour for SQL connectors. Subclasses supply the driver and catalog queries."""

from contextlib import contextmanager

from .base import ConnectorError, build_result


class SqlConnector:
    dialect = ""  # sqlglot dialect name
    default_schema = ""
    list_databases_sql = ""
    columns_sql = ""  # -> schema, table, column, data_type, is_nullable
    primary_keys_sql = ""  # -> schema, table, column
    foreign_keys_sql = ""  # -> schema, table, column, ref_schema, ref_table, ref_column
    row_counts_sql = ""  # -> schema, table, estimated rows (from catalog statistics, no table scans)
    driver_errors = (Exception,)

    def __init__(self, config):
        self.config = config

    # --- hooks for subclasses ---------------------------------------------------
    def _connect(self):
        raise NotImplementedError

    def _prepare_session(self, cursor):
        """Apply read-only mode and timeouts to the session where the engine supports it."""

    def _catalog_params(self):
        return ()

    # --- shared implementation ------------------------------------------------------
    @contextmanager
    def _cursor(self):
        try:
            conn = self._connect()
        except self.driver_errors as exc:
            raise ConnectorError(f"Could not connect: {_safe_message(exc, self.config)}") from None
        try:
            cursor = conn.cursor()
            self._prepare_session(cursor)
            yield cursor
        except self.driver_errors as exc:
            raise ConnectorError(f"Database error: {_safe_message(exc, self.config)}") from None
        finally:
            # Nothing is ever committed: every session ends with a rollback.
            try:
                conn.rollback()
            except Exception:  # best effort: the session may already be gone (e.g. after a timeout)
                pass
            conn.close()

    def _fetch(self, sql, params=(), limit=None):
        with self._cursor() as cursor:
            # sqlite3 rejects params=None, so only pass them when there are some.
            if params:
                cursor.execute(sql, params)
            else:
                cursor.execute(sql)
            columns = [col[0] for col in cursor.description or []]
            rows = cursor.fetchmany(limit) if limit else cursor.fetchall()
            return columns, [tuple(row) for row in rows]

    def test_connection(self):
        self._fetch("SELECT 1")

    def list_databases(self):
        _, rows = self._fetch(self.list_databases_sql)
        return sorted(row[0] for row in rows)

    def get_schema(self):
        params = self._catalog_params()
        _, column_rows = self._fetch(self.columns_sql, params)
        _, pk_rows = self._fetch(self.primary_keys_sql, params)
        _, fk_rows = self._fetch(self.foreign_keys_sql, params)

        primary_keys = {(s, t, c) for s, t, c in pk_rows}
        tables = {}
        seen = set()  # every table found, to report the total
        for schema, table, column, data_type, nullable in column_rows:
            name = self._table_name(schema, table)
            if name not in tables:
                seen.add(name)
                if len(tables) >= self.config.max_schema_tables and name not in self.config.include_tables:
                    continue
                tables[name] = {"name": name, "columns": [], "foreign_keys": []}
            tables[name]["columns"].append({
                "name": column,
                "type": data_type,
                "nullable": str(nullable).upper() in ("YES", "1", "TRUE"),
                "primary_key": (schema, table, column) in primary_keys,
            })
        for schema, table, column, ref_schema, ref_table, ref_column in fk_rows:
            name = self._table_name(schema, table)
            if name in tables:
                tables[name]["foreign_keys"].append({
                    "column": column,
                    "references": f"{self._table_name(ref_schema, ref_table)}.{ref_column}",
                })
        return {
            "db_type": self.config.db_type,
            "dialect": self.dialect,
            "tables": list(tables.values()),
            "total_items": len(seen),
        }

    def row_counts(self):
        """Estimated rows per table in one catalog query: {table name: count or None}."""
        if not self.row_counts_sql:
            return {}
        _, rows = self._fetch(self.row_counts_sql, self._catalog_params())
        # Negative estimates mean "never analysed" (PostgreSQL), so the count is unknown.
        return {
            self._table_name(schema, table): (int(count) if count is not None and count >= 0 else None)
            for schema, table, count in rows
        }

    def execute(self, sql):
        """Run an already-validated SELECT and return rows (fetching all if max_rows is None)."""
        limit = (self.config.max_rows + 1) if self.config.max_rows is not None else None
        columns, rows = self._fetch(sql, limit=limit)
        return build_result(columns, rows, self.config.max_rows)

    def _table_name(self, schema, table):
        return table if schema == self.default_schema else f"{schema}.{table}"


def _safe_message(exc, config):
    """Driver messages can echo connection details; strip the password just in case."""
    message = str(exc).strip().splitlines()[0] if str(exc).strip() else exc.__class__.__name__
    if config.password:
        message = message.replace(config.password, "***")
    return message[:300]
