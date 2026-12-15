"""Give existing connection documents the defaults for the schema-access fields.

MongoDB documents written before 0003 (or by an older server process) don't have these keys,
which Django would otherwise read back as None.
"""

from django.db import migrations

DEFAULTS = {"allowed_tables": [], "max_schema_tables": 200, "max_prompt_tables": 40, "sample_size": 50}


def backfill(apps, schema_editor):
    collection = schema_editor.connection.database["db_connections"]
    for field, value in DEFAULTS.items():
        collection.update_many({field: {"$exists": False}}, {"$set": {field: value}})
        collection.update_many({field: None}, {"$set": {field: value}})


class Migration(migrations.Migration):
    dependencies = [("database", "0003_databaseconnection_allowed_tables_and_more")]

    operations = [migrations.RunPython(backfill, migrations.RunPython.noop)]
