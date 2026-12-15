from rest_framework import serializers

from database.models import AuditLog


class AuditLogSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)

    class Meta:
        model = AuditLog
        fields = [
            "_id",
            "action",
            "resource_type",
            "resource_id",
            "status",
            "ip_address",
            "details",
            "created_at",
        ]
        read_only_fields = fields
