"""Existing users/tokens get empty strings for the new profile and device fields.

MongoDB documents written before 0006 don't have these keys, which Django would read back as None.
"""

from django.db import migrations

FIELDS = {
    "users": ["role", "business_name", "industry", "staff_size", "location"],
    "auth_tokens": ["device"],
}


def backfill(apps, schema_editor):
    database = schema_editor.connection.database
    for collection, fields in FIELDS.items():
        for field in fields:
            database[collection].update_many({field: {"$exists": False}}, {"$set": {field: ""}})


class Migration(migrations.Migration):
    dependencies = [("database", "0006_authtoken_device_user_business_name_user_industry_and_more")]

    operations = [migrations.RunPython(backfill, migrations.RunPython.noop)]
