"""Existing documents get defaults for the fields added in 0009.

MongoDB documents written before 0009 don't have these keys, which Django would read back as None.
"""

from django.db import migrations

DEFAULTS = {
    "users": {
        "is_staff": False,
        "two_factor_enabled": False,
        "two_factor_secret": "",
        "two_factor_pending_secret": "",
        "recovery_code_hashes": [],
    },
    "messages": {"feedback": "", "feedback_comment": ""},
    "db_connections": {
        "ssh_enabled": False,
        "ssh_host": "",
        "ssh_port": 22,
        "ssh_username": "",
        "encrypted_ssh_password": "",
        "encrypted_ssh_key": "",
        "ssh_host_key": "",
        "stored_file": "",
        "original_file_name": "",
    },
}


def backfill(apps, schema_editor):
    database = schema_editor.connection.database
    for collection, fields in DEFAULTS.items():
        for field, value in fields.items():
            database[collection].update_many({field: {"$exists": False}}, {"$set": {field: value}})


class Migration(migrations.Migration):
    dependencies = [("database", "0009_workspace_features")]

    operations = [migrations.RunPython(backfill, migrations.RunPython.noop)]
