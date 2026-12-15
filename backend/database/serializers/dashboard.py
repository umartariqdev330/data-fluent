from rest_framework import serializers

from database.models import ImportedSchema


class ImportedSchemaSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)

    class Meta:
        model = ImportedSchema
        fields = [
            "_id",
            "name",
            "db_type",
            "schema_data",
            "description",
            "created_at",
            "updated_at",
        ]
        read_only_fields = ["created_at", "updated_at"]
