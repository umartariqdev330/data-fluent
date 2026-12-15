from django.db import models


class DatabaseType(models.TextChoices):
    MYSQL = "mysql", "MySQL"
    POSTGRESQL = "postgresql", "PostgreSQL"
    MSSQL = "mssql", "Microsoft SQL Server"
    MONGODB = "mongodb", "MongoDB"
    # An uploaded CSV/Excel file, stored encrypted as an SQLite database.
    FILE = "file", "CSV / Excel file"


class DatabaseConnection(models.Model):
    """An external database a user connects to through the chatbot."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="connections")
    name = models.CharField(max_length=100)
    db_type = models.CharField(max_length=20, choices=DatabaseType.choices)
    host = models.CharField(max_length=255)
    port = models.PositiveIntegerField()
    database_name = models.CharField(max_length=128)
    username = models.CharField(max_length=128, blank=True)
    # Fernet-encrypted; never returned by the API.
    encrypted_password = models.TextField(blank=True)
    use_ssl = models.BooleanField(default=False)
    # MongoDB only: mongodb+srv:// scheme and the authentication database.
    use_srv = models.BooleanField(default=False)
    auth_source = models.CharField(max_length=128, blank=True)
    # Optional SSH tunnel through a bastion host. Password and key are Fernet-encrypted.
    ssh_enabled = models.BooleanField(default=False)
    ssh_host = models.CharField(max_length=255, blank=True)
    ssh_port = models.PositiveIntegerField(default=22)
    ssh_username = models.CharField(max_length=128, blank=True)
    encrypted_ssh_password = models.TextField(blank=True)
    encrypted_ssh_key = models.TextField(blank=True)
    # Fingerprint of the bastion's host key, remembered on first successful connection.
    ssh_host_key = models.CharField(max_length=200, blank=True)
    # FILE connections: the stored (encrypted) SQLite file and the original upload's name.
    stored_file = models.CharField(max_length=100, blank=True)
    original_file_name = models.CharField(max_length=255, blank=True)
    # Tables/collections the app may use. Empty means all of them (including ones added later).
    allowed_tables = models.JSONField(default=list, blank=True)
    # User-provided descriptions for tables/collections and individual columns/fields to guide the AI.
    table_descriptions = models.JSONField(default=dict, blank=True)
    column_descriptions = models.JSONField(default=dict, blank=True)
    # Schema limits the user can tune per connection.
    max_schema_tables = models.PositiveIntegerField(default=200)  # tables/collections read from the database
    max_prompt_tables = models.PositiveIntegerField(default=40)  # tables/collections sent to the AI per question
    sample_size = models.PositiveIntegerField(default=50)  # MongoDB documents sampled to infer fields
    last_tested_at = models.DateTimeField(null=True, blank=True)
    last_test_ok = models.BooleanField(null=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = "db_connections"
        ordering = ["-created_at"]
