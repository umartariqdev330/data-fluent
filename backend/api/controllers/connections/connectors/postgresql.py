import psycopg

from .sql_base import SqlConnector

SYSTEM_SCHEMAS = "('pg_catalog', 'information_schema', 'pg_toast')"


class PostgresConnector(SqlConnector):
    dialect = "postgres"
    default_schema = "public"
    driver_errors = (psycopg.Error,)

    list_databases_sql = "SELECT datname FROM pg_database WHERE NOT datistemplate AND datallowconn"
    columns_sql = f"""
        SELECT c.table_schema, c.table_name, c.column_name, c.data_type, c.is_nullable
        FROM information_schema.columns c
        JOIN information_schema.tables t
          ON t.table_schema = c.table_schema AND t.table_name = c.table_name
        WHERE c.table_schema NOT IN {SYSTEM_SCHEMAS} AND c.table_schema NOT LIKE 'pg_temp%'
        ORDER BY c.table_schema, c.table_name, c.ordinal_position
    """
    primary_keys_sql = f"""
        SELECT kcu.table_schema, kcu.table_name, kcu.column_name
        FROM information_schema.table_constraints tc
        JOIN information_schema.key_column_usage kcu
          ON kcu.constraint_name = tc.constraint_name AND kcu.table_schema = tc.table_schema
        WHERE tc.constraint_type = 'PRIMARY KEY' AND tc.table_schema NOT IN {SYSTEM_SCHEMAS}
    """
    foreign_keys_sql = f"""
        SELECT kcu.table_schema, kcu.table_name, kcu.column_name,
               ccu.table_schema, ccu.table_name, ccu.column_name
        FROM information_schema.table_constraints tc
        JOIN information_schema.key_column_usage kcu
          ON kcu.constraint_name = tc.constraint_name AND kcu.table_schema = tc.table_schema
        JOIN information_schema.constraint_column_usage ccu
          ON ccu.constraint_name = tc.constraint_name AND ccu.constraint_schema = tc.table_schema
        WHERE tc.constraint_type = 'FOREIGN KEY' AND tc.table_schema NOT IN {SYSTEM_SCHEMAS}
    """

    row_counts_sql = f"""
        SELECT n.nspname, c.relname, c.reltuples::bigint
        FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE c.relkind IN ('r', 'p') AND n.nspname NOT IN {SYSTEM_SCHEMAS} AND n.nspname NOT LIKE 'pg_temp%'
    """

    def _connect(self):
        cfg = self.config
        timeout_ms = cfg.query_timeout * 1000
        return psycopg.connect(
            host=cfg.host,
            port=cfg.port,
            dbname=cfg.database,
            user=cfg.username,
            password=cfg.password,
            connect_timeout=cfg.connect_timeout,
            sslmode="require" if cfg.use_ssl else "prefer",
            # Server-enforced read-only transactions and statement timeout.
            options=f"-c default_transaction_read_only=on -c statement_timeout={timeout_ms}",
        )
