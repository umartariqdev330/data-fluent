import pymssql

from .sql_base import SqlConnector


class MsSqlConnector(SqlConnector):
    dialect = "tsql"
    default_schema = "dbo"
    driver_errors = (pymssql.Error,)

    list_databases_sql = "SELECT name FROM sys.databases WHERE database_id > 4 AND state = 0"
    columns_sql = """
        SELECT c.TABLE_SCHEMA, c.TABLE_NAME, c.COLUMN_NAME, c.DATA_TYPE, c.IS_NULLABLE
        FROM INFORMATION_SCHEMA.COLUMNS c
        JOIN INFORMATION_SCHEMA.TABLES t
          ON t.TABLE_SCHEMA = c.TABLE_SCHEMA AND t.TABLE_NAME = c.TABLE_NAME
        WHERE c.TABLE_SCHEMA NOT IN ('sys', 'INFORMATION_SCHEMA')
        ORDER BY c.TABLE_SCHEMA, c.TABLE_NAME, c.ORDINAL_POSITION
    """
    primary_keys_sql = """
        SELECT kcu.TABLE_SCHEMA, kcu.TABLE_NAME, kcu.COLUMN_NAME
        FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc
        JOIN INFORMATION_SCHEMA.KEY_COLUMN_USAGE kcu
          ON kcu.CONSTRAINT_NAME = tc.CONSTRAINT_NAME AND kcu.TABLE_SCHEMA = tc.TABLE_SCHEMA
        WHERE tc.CONSTRAINT_TYPE = 'PRIMARY KEY'
    """
    foreign_keys_sql = """
        SELECT OBJECT_SCHEMA_NAME(fk.parent_object_id), OBJECT_NAME(fk.parent_object_id), cp.name,
               OBJECT_SCHEMA_NAME(fk.referenced_object_id), OBJECT_NAME(fk.referenced_object_id), cr.name
        FROM sys.foreign_key_columns fk
        JOIN sys.columns cp ON cp.object_id = fk.parent_object_id AND cp.column_id = fk.parent_column_id
        JOIN sys.columns cr ON cr.object_id = fk.referenced_object_id AND cr.column_id = fk.referenced_column_id
    """
    row_counts_sql = """
        SELECT s.name, t.name, SUM(p.rows)
        FROM sys.tables t
        JOIN sys.schemas s ON s.schema_id = t.schema_id
        JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
        GROUP BY s.name, t.name
    """

    def _connect(self):
        cfg = self.config
        options = {"encryption": "require"} if cfg.use_ssl else {}
        return pymssql.connect(
            server=cfg.host,
            port=str(cfg.port),
            user=cfg.username,
            password=cfg.password,
            database=cfg.database,
            login_timeout=cfg.connect_timeout,
            timeout=cfg.query_timeout,  # per-query timeout in seconds
            autocommit=False,
            **options,
        )

    def _prepare_session(self, cursor):
        # SQL Server has no session-wide read-only switch. Writes are blocked by query
        # validation, and the session always ends with a rollback (see SqlConnector).
        cursor.execute("SET LOCK_TIMEOUT %d" % (self.config.query_timeout * 1000))
