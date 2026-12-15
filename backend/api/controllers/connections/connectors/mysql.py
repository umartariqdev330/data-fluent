import pymysql

from .sql_base import SqlConnector

SYSTEM_DATABASES = {"information_schema", "mysql", "performance_schema", "sys"}


class MySqlConnector(SqlConnector):
    dialect = "mysql"
    driver_errors = (pymysql.MySQLError,)

    list_databases_sql = "SHOW DATABASES"
    columns_sql = """
        SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE
        FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = %s
        ORDER BY TABLE_NAME, ORDINAL_POSITION
    """
    primary_keys_sql = """
        SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME
        FROM information_schema.KEY_COLUMN_USAGE
        WHERE TABLE_SCHEMA = %s AND CONSTRAINT_NAME = 'PRIMARY'
    """
    foreign_keys_sql = """
        SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME,
               REFERENCED_TABLE_SCHEMA, REFERENCED_TABLE_NAME, REFERENCED_COLUMN_NAME
        FROM information_schema.KEY_COLUMN_USAGE
        WHERE TABLE_SCHEMA = %s AND REFERENCED_TABLE_NAME IS NOT NULL
    """
    row_counts_sql = """
        SELECT TABLE_SCHEMA, TABLE_NAME, TABLE_ROWS
        FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = %s AND TABLE_TYPE = 'BASE TABLE'
    """

    @property
    def default_schema(self):
        return self.config.database

    def _connect(self):
        cfg = self.config
        return pymysql.connect(
            host=cfg.host,
            port=cfg.port,
            user=cfg.username,
            password=cfg.password,
            database=cfg.database,
            connect_timeout=cfg.connect_timeout,
            read_timeout=cfg.query_timeout + 5,
            write_timeout=cfg.query_timeout + 5,
            ssl={} if cfg.use_ssl else None,
            charset="utf8mb4",
            autocommit=False,
        )

    def _prepare_session(self, cursor):
        cursor.execute("SET SESSION TRANSACTION READ ONLY")
        try:
            cursor.execute(f"SET SESSION max_execution_time = {int(self.config.query_timeout * 1000)}")
        except pymysql.MySQLError:
            # MariaDB uses a different variable; read_timeout still bounds the query.
            cursor.execute(f"SET SESSION max_statement_time = {int(self.config.query_timeout)}")

    def _catalog_params(self):
        return (self.config.database,)

    def list_databases(self):
        return [name for name in super().list_databases() if name not in SYSTEM_DATABASES]
