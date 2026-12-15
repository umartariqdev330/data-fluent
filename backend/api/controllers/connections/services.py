from pathlib import Path

from bson import ObjectId
from django.conf import settings
from django.core.cache import cache
from django.utils import timezone
from rest_framework import status

from api.encrypted_files import uploads
from api.errors import AppError
from database.models import DatabaseConnection, DatabaseType, TeamMember, TeamRole

from . import file_import
from .connectors import ConnectionConfig, ConnectorError, get_connector
from .ssh_tunnel import fetch_host_key_fingerprint, open_tunnel
from .security import (
    decrypt_secret,
    encrypt_secret,
    ensure_host_allowed,
    log_audit_event,
    validate_port,
)

SCHEMA_CACHE_SECONDS = 300

# Changing any of these means the server talks to the database differently, so the last test no longer applies.
CONNECTION_FIELDS = {"db_type", "host", "port", "database_name", "username", "use_ssl", "use_srv", "auth_source"}
SSH_FIELDS = {"ssh_enabled", "ssh_host", "ssh_port", "ssh_username"}


# What each role may do with a database: "use" = ask questions and see the schema,
# "create" = also save reports, alerts and shared work, "manage" = also edit, delete and choose tables.
ROLE_PERMISSIONS = {
    "owner": {"use", "create", "manage"},
    TeamRole.ADMIN: {"use", "create", "manage"},
    TeamRole.ANALYST: {"use", "create"},
    TeamRole.VIEWER: {"use"},
}
DENIED_MESSAGES = {
    "create": "Viewers can ask questions, but can't create reports, alerts or pins on a shared database.",
    "manage": "Only the owner or a team admin can change this database.",
}


def get_user_connection(user, connection_id, need="use"):
    """A connection the user owns or that was shared with them through a team, checked for `need`.

    Connections the user can't see are indistinguishable from missing ones.
    """
    if not ObjectId.is_valid(str(connection_id)):
        raise AppError("Connection not found.", status.HTTP_404_NOT_FOUND)
    connection = DatabaseConnection.objects.filter(pk=ObjectId(str(connection_id))).select_related("user").first()
    role = access_role(user, connection) if connection else None
    if role is None:
        raise AppError("Connection not found.", status.HTTP_404_NOT_FOUND)
    if need not in ROLE_PERMISSIONS[role]:
        raise AppError(DENIED_MESSAGES[need], status.HTTP_403_FORBIDDEN)
    connection.access_role = role
    return connection


def access_role(user, connection):
    """"owner", a team role, or None when the user has no access to this connection."""
    if connection.user_id == user.pk:
        return "owner"
    membership = TeamMember.objects.filter(owner_id=connection.user_id, member=user, status="active").first()
    return membership.role if membership else None


def can(user, connection, need):
    role = access_role(user, connection) if connection else None
    return role is not None and need in ROLE_PERMISSIONS[role]


def list_user_connections(user):
    """The user's own connections first, then those shared with them (each tagged with `access_role`)."""
    own = list(DatabaseConnection.objects.filter(user=user))
    for connection in own:
        connection.access_role = "owner"
    roles = {m.owner_id: m.role for m in TeamMember.objects.filter(member=user, status="active")}
    shared = list(DatabaseConnection.objects.filter(user_id__in=list(roles)).select_related("user")) if roles else []
    for connection in shared:
        connection.access_role = roles[connection.user_id]
    return own + shared


def create_connection(user, data, ip_address=""):
    data = dict(data)
    if "port" in data:
        data["port"] = validate_port(data["port"])
    password = data.pop("password", "")
    ssh_password = data.pop("ssh_password", "")
    ssh_key = data.pop("ssh_private_key", "")
    conn = DatabaseConnection.objects.create(
        user=user,
        encrypted_password=encrypt_secret(password),
        encrypted_ssh_password=encrypt_secret(ssh_password),
        encrypted_ssh_key=encrypt_secret(ssh_key),
        **data,
    )
    conn.access_role = "owner"
    log_audit_event(
        user,
        "connection_created",
        "connection",
        conn.pk,
        ip_address=ip_address,
        details={"name": conn.name, "db_type": conn.db_type, "database": conn.database_name},
    )
    return conn


def update_connection(connection, data, ip_address=""):
    data = dict(data)
    if "port" in data:
        data["port"] = validate_port(data["port"])
    password = data.pop("password", None)
    ssh_password = data.pop("ssh_password", None)
    ssh_key = data.pop("ssh_private_key", None)
    if connection.db_type == DatabaseType.FILE:
        # An uploaded file has no server details to change; only its name and table settings.
        data = {k: v for k, v in data.items() if k not in CONNECTION_FIELDS | SSH_FIELDS}
    changed = {field for field, value in data.items() if getattr(connection, field) != value}
    for field, value in data.items():
        setattr(connection, field, value)
    # A blank or missing password/key keeps the stored one.
    if password:
        connection.encrypted_password = encrypt_secret(password)
    if ssh_password:
        connection.encrypted_ssh_password = encrypt_secret(ssh_password)
    if ssh_key:
        connection.encrypted_ssh_key = encrypt_secret(ssh_key)
    if not connection.ssh_enabled:
        connection.encrypted_ssh_password = connection.encrypted_ssh_key = connection.ssh_host_key = ""
    elif "ssh_host" in changed or "ssh_port" in changed:
        connection.ssh_host_key = ""  # a different bastion: learn its key again on the next test
    if password or ssh_password or ssh_key or changed & (CONNECTION_FIELDS | SSH_FIELDS):
        connection.last_test_ok = None
    connection.save()
    log_audit_event(
        connection.user,
        "connection_updated",
        "connection",
        connection.pk,
        ip_address=ip_address,
        details={"name": connection.name, "changed_fields": list(changed)},
    )
    return connection


def delete_connection(connection, ip_address=""):
    conn_id = connection.pk
    user = connection.user
    name = connection.name
    connection.delete()
    log_audit_event(
        user,
        "connection_deleted",
        "connection",
        conn_id,
        ip_address=ip_address,
        details={"name": name},
    )


def create_file_connection(user, name, file_name, data, ip_address=""):
    """Store an uploaded CSV/Excel file (encrypted) as a queryable connection."""
    database, tables = file_import.build_database(file_name, data)
    stored = uploads.save(database)
    conn = DatabaseConnection.objects.create(
        user=user,
        name=(name or Path(file_name).stem)[:100],
        db_type=DatabaseType.FILE,
        host="uploaded-file",
        port=0,
        database_name=file_name[:128],
        original_file_name=file_name[:255],
        stored_file=stored,
        last_tested_at=timezone.now(),
        last_test_ok=True,
    )
    conn.access_role = "owner"
    log_audit_event(
        user,
        "connection_created",
        "connection",
        conn.pk,
        ip_address=ip_address,
        details={"name": conn.name, "db_type": conn.db_type, "tables": [t["name"] for t in tables]},
    )
    return conn, tables


def build_config(source, password=None, ssh_password=None, ssh_key=None):
    """Build a connector config from a saved connection or from validated form data."""
    get = source.get if isinstance(source, dict) else lambda key, default=None: getattr(source, key, default)
    if password is None:
        password = decrypt_secret(get("encrypted_password", ""))
    ssh = bool(get("ssh_enabled", False))
    if ssh and ssh_password is None:
        ssh_password = decrypt_secret(get("encrypted_ssh_password", ""))
    if ssh and ssh_key is None:
        ssh_key = decrypt_secret(get("encrypted_ssh_key", ""))
    return ConnectionConfig(
        ssh_host=(get("ssh_host", "") or "") if ssh else "",
        ssh_port=get("ssh_port", 22) or 22,
        ssh_username=get("ssh_username", "") or "",
        ssh_password=ssh_password or "",
        ssh_private_key=ssh_key or "",
        ssh_host_key=get("ssh_host_key", "") or "",
        stored_file=get("stored_file", "") or "",
        db_type=get("db_type"),
        host=get("host"),
        port=get("port"),
        database=get("database_name"),
        username=get("username", "") or "",
        password=password or "",
        use_ssl=bool(get("use_ssl", False)),
        use_srv=bool(get("use_srv", False)),
        auth_source=get("auth_source", "") or "",
        connect_timeout=settings.CONNECT_TIMEOUT_SECONDS,
        query_timeout=settings.QUERY_TIMEOUT_SECONDS,
        max_rows=settings.QUERY_MAX_ROWS,
        max_schema_tables=get("max_schema_tables", 200) or 200,
        sample_size=get("sample_size", 50) or 50,
        include_tables=frozenset(get("allowed_tables", None) or []),
    )


def open_connector(config):
    """Every outbound connection goes through this host check first.

    Uploaded files are local, and a database behind an SSH tunnel is reached through the
    bastion (whose host was checked when the tunnel opened).
    """
    if config.db_type != DatabaseType.FILE and not config.tunneled:
        ensure_host_allowed(config.host, config.use_srv)
    return get_connector(config)


def run_connector(config, action, *args):
    try:
        with open_tunnel(config) as routed:
            return getattr(open_connector(routed), action)(*args)
    except ConnectorError as exc:
        raise AppError(str(exc), status.HTTP_502_BAD_GATEWAY) from None


def test_config(config):
    """Return (ok, message). Never raises for connection failures."""
    try:
        run_connector(config, "test_connection")
    except AppError as exc:
        return False, str(exc.detail)
    return True, "Connection successful."


def test_saved_connection(connection):
    if connection.ssh_enabled and not connection.ssh_host_key:
        # Trust on first use: remember the bastion's host key so later connections can verify it.
        try:
            connection.ssh_host_key = fetch_host_key_fingerprint(build_config(connection))
            connection.save(update_fields=["ssh_host_key"])
        except (ConnectorError, AppError):
            pass  # the test below reports the problem
    ok, message = test_config(build_config(connection))
    connection.last_tested_at = timezone.now()
    connection.last_test_ok = ok
    connection.save(update_fields=["last_tested_at", "last_test_ok"])
    return ok, message


def list_databases(connection):
    return run_connector(build_config(connection), "list_databases")


def get_full_schema(connection):
    """Schema metadata (names and types only) as read from the database, cached per connection version."""
    key = f"schema:{connection.pk}:{connection.updated_at.timestamp()}"
    schema = cache.get(key)
    if schema is None:
        schema = run_connector(build_config(connection), "get_schema")
        cache.set(key, schema, SCHEMA_CACHE_SECONDS)
    return schema


ROW_COUNT_CACHE_SECONDS = 600


def get_row_counts(connection):
    """Estimated rows per table/collection from catalog metadata, in one round trip, cached."""
    key = f"row_counts:{connection.pk}:{connection.updated_at.timestamp()}"
    counts = cache.get(key)
    if counts is None:
        counts = run_connector(build_config(connection), "row_counts")
        cache.set(key, counts, ROW_COUNT_CACHE_SECONDS)
    return counts


def schema_items(schema):
    """Tables (SQL) or collections (MongoDB) of a schema."""
    return schema.get(_items_key(schema), [])


def item_columns(item):
    """Columns of a table, or fields of a collection, as [{"name", "type", ...}]."""
    if "columns" in item:
        return item["columns"]
    return [{"name": f["name"], "type": "/".join(f.get("types", []))} for f in item.get("fields", [])]


def _items_key(schema):
    return "collections" if "collections" in schema else "tables"


def _enrich_items_with_descriptions(items, table_descriptions, column_descriptions):
    table_desc = table_descriptions or {}
    col_desc = column_descriptions or {}
    enriched = []
    for item in items:
        name = item["name"]
        item_copy = dict(item)
        item_copy["description"] = table_desc.get(name, "")
        table_cols = col_desc.get(name)
        if not isinstance(table_cols, dict):
            table_cols = {}  # tolerate malformed data saved before validation existed
        if "columns" in item_copy:
            item_copy["columns"] = [
                {**col, "description": table_cols.get(col["name"], "")}
                for col in item_copy["columns"]
            ]
        elif "fields" in item_copy:
            item_copy["fields"] = [
                {**fld, "description": table_cols.get(fld["name"], "")}
                for fld in item_copy["fields"]
            ]
        enriched.append(item_copy)
    return enriched


def get_schema(connection):
    """Only the tables the user selected, enriched with user-defined descriptions."""
    schema = get_full_schema(connection)
    allowed = set(connection.allowed_tables or [])
    key = _items_key(schema)
    items = schema[key]
    if allowed:
        items = [item for item in items if item["name"] in allowed]
    enriched = _enrich_items_with_descriptions(
        items,
        getattr(connection, "table_descriptions", {}),
        getattr(connection, "column_descriptions", {}),
    )
    return {**schema, key: enriched}


def describe_schema(connection):
    """Full schema for the UI, with each table marked as selected or not, plus user descriptions and limits."""
    schema = get_full_schema(connection)
    key = _items_key(schema)
    allowed = set(connection.allowed_tables or [])
    items = [{**item, "selected": not allowed or item["name"] in allowed} for item in schema[key]]
    table_desc = getattr(connection, "table_descriptions", {}) or {}
    col_desc = getattr(connection, "column_descriptions", {}) or {}
    enriched = _enrich_items_with_descriptions(items, table_desc, col_desc)
    return {
        **schema,
        key: enriched,
        "all_selected": not allowed,
        "table_descriptions": table_desc,
        "column_descriptions": col_desc,
        "max_schema_tables": connection.max_schema_tables,
        "max_prompt_tables": connection.max_prompt_tables,
    }

