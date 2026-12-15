import re

from rest_framework import serializers

from database.models import DatabaseConnection, DatabaseType

# Hostname or IPv4/IPv6 literal; no scheme, path, credentials or whitespace.
HOST_PATTERN = re.compile(r"^[A-Za-z0-9.\-:\[\]_]+$")

# Bounds for the user-tunable schema limits.
LIMITS = {
    "max_schema_tables": (1, 1000),
    "max_prompt_tables": (1, 200),
    "sample_size": (10, 500),
}


# Descriptions guide the AI; they are user text sent with the schema, so keep them short.
MAX_TABLE_DESCRIPTION = 500
MAX_COLUMN_DESCRIPTION = 300
MAX_DESCRIBED_TABLES = 2000
MAX_DESCRIBED_COLUMNS = 20000


def _check_name(name):
    if not isinstance(name, str) or not name.strip() or len(name) > 300:
        raise serializers.ValidationError("Table and column names must be text of at most 300 characters.")


def _description(name, raw, limit):
    """One line of plain text (no comment markers that would break the prompt's schema format)."""
    _check_name(name)
    if raw is None:
        return ""
    if not isinstance(raw, str):
        raise serializers.ValidationError(f'The description for "{name}" must be text.')
    text = " ".join(raw.replace("/*", " ").replace("*/", " ").split())
    if len(text) > limit:
        raise serializers.ValidationError(f'The description for "{name}" is too long (maximum {limit} characters).')
    return text


class DatabaseConnectionSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    # Write-only: the stored password is encrypted and never returned.
    password = serializers.CharField(write_only=True, required=False, allow_blank=True, max_length=512)
    has_password = serializers.SerializerMethodField()
    allowed_tables = serializers.ListField(
        child=serializers.CharField(max_length=300), max_length=5000, required=False
    )
    table_descriptions = serializers.DictField(required=False, default=dict)
    column_descriptions = serializers.DictField(required=False, default=dict)
    # SSH tunnel secrets are write-only too.
    ssh_password = serializers.CharField(write_only=True, required=False, allow_blank=True, max_length=512)
    ssh_private_key = serializers.CharField(write_only=True, required=False, allow_blank=True, max_length=20000)
    has_ssh_password = serializers.SerializerMethodField()
    has_ssh_key = serializers.SerializerMethodField()
    # "owner", or the team role this user has on someone else's database.
    access_role = serializers.SerializerMethodField()
    owner_name = serializers.SerializerMethodField()

    class Meta:
        model = DatabaseConnection
        fields = [
            "_id", "name", "db_type", "host", "port", "database_name", "username", "password",
            "has_password", "use_ssl", "use_srv", "auth_source", "allowed_tables", "table_descriptions",
            "column_descriptions", "max_schema_tables", "max_prompt_tables", "sample_size",
            "last_tested_at", "last_test_ok", "ssh_enabled", "ssh_host", "ssh_port", "ssh_username",
            "ssh_password", "ssh_private_key", "has_ssh_password", "has_ssh_key", "ssh_host_key",
            "original_file_name", "access_role", "owner_name", "created_at", "updated_at",
        ]
        read_only_fields = [
            "last_tested_at", "last_test_ok", "ssh_host_key", "original_file_name", "created_at", "updated_at",
        ]

    def get_has_password(self, obj):
        return bool(obj.encrypted_password)

    def get_has_ssh_password(self, obj):
        return bool(obj.encrypted_ssh_password)

    def get_has_ssh_key(self, obj):
        return bool(obj.encrypted_ssh_key)

    def get_access_role(self, obj):
        return getattr(obj, "access_role", "owner")

    def get_owner_name(self, obj):
        if getattr(obj, "access_role", "owner") == "owner":
            return ""
        return obj.user.name or obj.user.email

    def validate_ssh_host(self, value):
        value = value.strip()
        if value and not HOST_PATTERN.match(value):
            raise serializers.ValidationError("Enter a hostname or IP address only.")
        return value

    def validate_host(self, value):
        value = value.strip()
        if not HOST_PATTERN.match(value):
            raise serializers.ValidationError("Enter a hostname or IP address only (no scheme, path or credentials).")
        return value

    def validate_port(self, value):
        if not 1 <= value <= 65535:
            raise serializers.ValidationError("Port must be between 1 and 65535.")
        return value

    def validate_allowed_tables(self, value):
        return list(dict.fromkeys(value))  # drop duplicates, keep order

    def validate_table_descriptions(self, value):
        """{"table": "what it holds"}; empty ones are dropped."""
        if len(value) > MAX_DESCRIBED_TABLES:
            raise serializers.ValidationError(f"Describe at most {MAX_DESCRIBED_TABLES} tables.")
        return {name: text for name, raw in value.items() if (text := _description(name, raw, MAX_TABLE_DESCRIPTION))}

    def validate_column_descriptions(self, value):
        """{"table": {"column": "what it means"}}; empty ones are dropped."""
        if len(value) > MAX_DESCRIBED_TABLES:
            raise serializers.ValidationError(f"Describe at most {MAX_DESCRIBED_TABLES} tables.")
        cleaned, count = {}, 0
        for table, columns in value.items():
            _check_name(table)
            if not isinstance(columns, dict):
                raise serializers.ValidationError(f'Column descriptions for "{table}" must be a mapping of column to text.')
            described = {
                column: text for column, raw in columns.items() if (text := _description(column, raw, MAX_COLUMN_DESCRIPTION))
            }
            count += len(described)
            if described:
                cleaned[str(table)] = described
        if count > MAX_DESCRIBED_COLUMNS:
            raise serializers.ValidationError(f"Describe at most {MAX_DESCRIBED_COLUMNS} columns.")
        return cleaned

    def validate(self, attrs):
        for field, (low, high) in LIMITS.items():
            if field in attrs and not low <= attrs[field] <= high:
                raise serializers.ValidationError({field: f"Must be between {low} and {high}."})
        db_type = attrs.get("db_type", getattr(self.instance, "db_type", None))
        is_file = self.instance is not None and self.instance.db_type == DatabaseType.FILE
        if attrs.get("db_type") == DatabaseType.FILE and not is_file:
            raise serializers.ValidationError({"db_type": "Upload a CSV or Excel file to add file data."})
        if self.instance is not None and self.instance.db_type == DatabaseType.FILE and "db_type" in attrs:
            attrs.pop("db_type")
        if db_type != DatabaseType.MONGODB:
            attrs["use_srv"] = False
            attrs["auth_source"] = ""

        def current(field, default=""):
            return attrs.get(field, getattr(self.instance, field, default) if self.instance else default)

        if current("ssh_enabled", False):
            if not current("ssh_host") or not current("ssh_username"):
                raise serializers.ValidationError({"ssh_host": "Enter the SSH host and username for the tunnel."})
            has_secret = attrs.get("ssh_password") or attrs.get("ssh_private_key") or (
                self.instance is not None
                and (self.instance.encrypted_ssh_password or self.instance.encrypted_ssh_key)
            )
            if not has_secret:
                raise serializers.ValidationError({"ssh_password": "Enter an SSH password or private key."})
            if current("use_srv", False):
                raise serializers.ValidationError({"use_srv": "mongodb+srv can't be used through an SSH tunnel."})
            port = current("ssh_port", 22) or 22
            if not 1 <= port <= 65535:
                raise serializers.ValidationError({"ssh_port": "Port must be between 1 and 65535."})
        return attrs
