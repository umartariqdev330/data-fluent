from database.models import DatabaseType

from .base import ConnectionConfig, ConnectorError
from .file import FileConnector
from .mongodb import MongoConnector
from .mssql import MsSqlConnector
from .mysql import MySqlConnector
from .postgresql import PostgresConnector

CONNECTORS = {
    DatabaseType.MYSQL: MySqlConnector,
    DatabaseType.POSTGRESQL: PostgresConnector,
    DatabaseType.MSSQL: MsSqlConnector,
    DatabaseType.MONGODB: MongoConnector,
    DatabaseType.FILE: FileConnector,
}


def get_connector(config):
    return CONNECTORS[config.db_type](config)


__all__ = ["ConnectionConfig", "ConnectorError", "get_connector"]
