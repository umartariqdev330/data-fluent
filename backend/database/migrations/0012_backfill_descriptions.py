"""Existing connections get empty table/column descriptions.

MongoDB documents written before 0011 don't have these keys, which Django would read back as None.
"""

from django.db import migrations


def backfill(apps, schema_editor):
    connections = schema_editor.connection.database["db_connections"]
    for field in ("table_descriptions", "column_descriptions"):
        connections.update_many({field: {"$exists": False}}, {"$set": {field: {}}})


class Migration(migrations.Migration):
    dependencies = [("database", "0011_databaseconnection_column_descriptions_and_more")]

    operations = [migrations.RunPython(backfill, migrations.RunPython.noop)]
