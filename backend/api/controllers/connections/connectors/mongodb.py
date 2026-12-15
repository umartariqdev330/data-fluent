from contextlib import contextmanager

from bson import ObjectId
from pymongo import MongoClient
from pymongo.errors import PyMongoError

from .base import ConnectorError, build_result

SYSTEM_DATABASES = {"admin", "local", "config"}
MAX_FIELD_DEPTH = 3
MAX_FIELDS_PER_COLLECTION = 80


class MongoConnector:
    dialect = "mongodb"

    def __init__(self, config):
        self.config = config

    @contextmanager
    def _client(self):
        cfg = self.config
        timeout_ms = cfg.connect_timeout * 1000
        options = {
            "username": cfg.username or None,
            "password": cfg.password or None,
            "tls": cfg.use_ssl or cfg.use_srv,
            "serverSelectionTimeoutMS": timeout_ms,
            "connectTimeoutMS": timeout_ms,
            "socketTimeoutMS": (cfg.query_timeout + 5) * 1000,
            "appname": "datafluent",
        }
        if cfg.username and cfg.auth_source:
            options["authSource"] = cfg.auth_source
        if cfg.tunneled:
            # Through an SSH tunnel only the forwarded host is reachable; don't follow replica-set members.
            options["directConnection"] = True
        client = None
        try:
            if cfg.use_srv:
                client = MongoClient(f"mongodb+srv://{cfg.host}/", **options)
            else:
                client = MongoClient(host=cfg.host, port=cfg.port, **options)
            yield client
        except PyMongoError as exc:
            raise ConnectorError(f"Database error: {_safe_message(exc, cfg)}") from None
        finally:
            if client is not None:
                client.close()

    def _db(self, client):
        return client[self.config.database]

    def test_connection(self):
        with self._client() as client:
            self._db(client).command("ping")

    def list_databases(self):
        with self._client() as client:
            try:
                names = client.list_database_names()
            except PyMongoError:
                # Users scoped to one database may not be allowed to list others.
                return [self.config.database]
            return sorted(n for n in names if n not in SYSTEM_DATABASES)

    def get_schema(self):
        """Infer field names and types from a sample. Sampled values never leave this method."""
        max_time = self.config.query_timeout * 1000
        collections = []
        with self._client() as client:
            db = self._db(client)
            names = sorted(n for n in db.list_collection_names() if not n.startswith("system."))
            limit = self.config.max_schema_tables
            chosen = names[:limit] + [n for n in names[limit:] if n in self.config.include_tables]
            for name in chosen:
                sample = db[name].aggregate([{"$sample": {"size": self.config.sample_size}}], maxTimeMS=max_time)
                field_types = {}
                for doc in sample:
                    _collect_fields(doc, "", 1, field_types)
                fields = [
                    {"name": field, "types": sorted(types)}
                    for field, types in list(field_types.items())[:MAX_FIELDS_PER_COLLECTION]
                ]
                collections.append({"name": name, "fields": fields})
        return {
            "db_type": self.config.db_type,
            "dialect": self.dialect,
            "collections": collections,
            "total_items": len(names),
        }

    def row_counts(self):
        """Estimated documents per collection, from collection metadata (no scans)."""
        max_time = self.config.query_timeout * 1000
        with self._client() as client:
            db = self._db(client)
            names = sorted(n for n in db.list_collection_names() if not n.startswith("system."))
            return {
                name: db[name].estimated_document_count(maxTimeMS=max_time)
                for name in names[: self.config.max_schema_tables]
            }

    def execute(self, spec):
        """Run an already-validated query spec: {"collection", "operation", ...}."""
        max_rows = self.config.max_rows
        max_time = self.config.query_timeout * 1000
        with self._client() as client:
            collection = self._db(client)[spec["collection"]]
            if spec["operation"] == "find":
                cursor = collection.find(
                    spec.get("filter") or {},
                    projection=spec.get("projection") or None,
                    sort=list((spec.get("sort") or {}).items()) or None,
                    limit=spec.get("limit") or 0,
                    max_time_ms=max_time,
                )
            else:
                cursor = collection.aggregate(spec["pipeline"], maxTimeMS=max_time)
            docs = []
            for doc in cursor:
                docs.append(doc)
                if max_rows is not None and len(docs) > max_rows:
                    break
        return _documents_to_result(docs, max_rows)


def _collect_fields(value, prefix, depth, field_types):
    for key, item in value.items():
        path = f"{prefix}{key}"
        field_types.setdefault(path, set()).add(_type_name(item))
        if isinstance(item, dict) and depth < MAX_FIELD_DEPTH:
            _collect_fields(item, f"{path}.", depth + 1, field_types)
        elif isinstance(item, list) and item and isinstance(item[0], dict) and depth < MAX_FIELD_DEPTH:
            _collect_fields(item[0], f"{path}.", depth + 1, field_types)


def _type_name(value):
    if value is None:
        return "null"
    if isinstance(value, ObjectId):
        return "objectId"
    if isinstance(value, bool):
        return "bool"
    if isinstance(value, dict):
        return "object"
    if isinstance(value, list):
        return "array"
    return type(value).__name__


def _documents_to_result(docs, max_rows=None):
    columns = []
    target_docs = docs[:max_rows] if max_rows is not None else docs
    for doc in target_docs:
        for key in doc:
            if key not in columns:
                columns.append(key)
    rows = [[doc.get(col) for col in columns] for doc in target_docs]
    return build_result(columns, rows, max_rows)


def _safe_message(exc, config):
    message = str(exc).split(", Timeout:")[0].strip() or exc.__class__.__name__
    if config.password:
        message = message.replace(config.password, "***")
    return message[:300]
