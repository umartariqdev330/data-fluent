from rest_framework import serializers

from database.models import SavedQuery


class SavedQuerySerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    connection_id = serializers.CharField(required=False, allow_null=True, allow_blank=True)

    class Meta:
        model = SavedQuery
        fields = [
            "_id",
            "title",
            "query",
            "db_type",
            "connection_id",
            "explanation",
            "tags",
            "created_at",
            "updated_at",
        ]
        read_only_fields = ["created_at", "updated_at"]
