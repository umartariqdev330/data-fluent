"""Shared types and helpers for external database connectors."""

import base64
import datetime
import decimal
import uuid
from dataclasses import dataclass

from bson import ObjectId


@dataclass(frozen=True)
class ConnectionConfig:
    db_type: str
    host: str
    port: int
    database: str
    username: str
    password: str
    use_ssl: bool = False
    use_srv: bool = False
    auth_source: str = ""
    connect_timeout: int = 10
    query_timeout: int = 15
    max_rows: int = 500
    max_schema_tables: int = 200
    sample_size: int = 50
    # Selected tables are always read, even beyond max_schema_tables.
    include_tables: frozenset = frozenset()
    # Optional SSH tunnel (see ssh_tunnel.py). `tunneled` is set on the config that points at the tunnel.
    ssh_host: str = ""
    ssh_port: int = 22
    ssh_username: str = ""
    ssh_password: str = ""
    ssh_private_key: str = ""
    ssh_host_key: str = ""
    tunneled: bool = False
    # FILE connections: name of the stored, encrypted SQLite file.
    stored_file: str = ""


class ConnectorError(Exception):
    """A failure that is safe to show to the user (no credentials or data inside)."""


def to_json_safe(value):
    """Convert driver values (Decimal, datetime, bytes, ObjectId, ...) into JSON-friendly values."""
    if value is None or isinstance(value, (bool, int, float, str)):
        return value
    if isinstance(value, decimal.Decimal):
        return int(value) if value == value.to_integral_value() else float(value)
    if isinstance(value, (datetime.datetime, datetime.date, datetime.time)):
        return value.isoformat()
    if isinstance(value, datetime.timedelta):
        return value.total_seconds()
    if isinstance(value, (ObjectId, uuid.UUID)):
        return str(value)
    if isinstance(value, (bytes, bytearray, memoryview)):
        return base64.b64encode(bytes(value)).decode()
    if isinstance(value, dict):
        return {str(k): to_json_safe(v) for k, v in value.items()}
    if isinstance(value, (list, tuple, set)):
        return [to_json_safe(v) for v in value]
    return str(value)


def build_result(columns, rows, max_rows=None):
    """Normalise tabular output. `rows` may hold one extra row used to detect truncation."""
    if max_rows is not None:
        truncated = len(rows) > max_rows
        rows = rows[:max_rows]
    else:
        truncated = False
    return {
        "columns": list(columns),
        "rows": [[to_json_safe(v) for v in row] for row in rows],
        "row_count": len(rows),
        "truncated": truncated,
    }
