from rest_framework import serializers, status
from rest_framework.decorators import api_view
from rest_framework.response import Response

from database.models import Alert

from . import services


class AlertSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    connection_id = serializers.CharField(required=False)
    connection_name = serializers.SerializerMethodField()
    description = serializers.SerializerMethodField()

    class Meta:
        model = Alert
        fields = [
            "_id", "name", "question", "query", "connection_id", "connection_name", "column", "operator",
            "threshold", "frequency", "recipient_email", "is_enabled", "description", "last_value",
            "last_checked_at", "last_triggered_at", "last_status", "last_error", "next_check_at", "created_at",
        ]
        read_only_fields = [
            "question", "last_value", "last_checked_at", "last_triggered_at", "last_status", "last_error",
            "next_check_at", "created_at",
        ]
        extra_kwargs = {"query": {"required": False}, "name": {"required": False}}

    def get_connection_name(self, obj):
        return obj.connection.name

    def get_description(self, obj):
        return services.describe(obj)

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data["connection_id"] = str(instance.connection_id)
        return data


@api_view(["GET", "POST"])
def alert_list(request):
    if request.method == "GET":
        return Response(AlertSerializer(services.list_alerts(request.user), many=True).data)
    serializer = AlertSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    data = serializer.validated_data
    if not data.get("query") or not data.get("connection_id"):
        raise serializers.ValidationError({"query": "Choose a database and a query to watch."})
    data.setdefault("name", "Alert")
    alert = services.create_alert(request.user, data)
    return Response(AlertSerializer(alert).data, status=status.HTTP_201_CREATED)


@api_view(["POST"])
def alert_from_answer(request, message_id):
    serializer = AlertSerializer(data=request.data, partial=True)
    serializer.is_valid(raise_exception=True)
    data = {k: v for k, v in serializer.validated_data.items() if k not in ("query", "connection_id")}
    for field in ("operator", "threshold"):
        if field not in data:
            raise serializers.ValidationError({field: "This field is required."})
    alert = services.create_from_answer(request.user, message_id, data)
    return Response(AlertSerializer(alert).data, status=status.HTTP_201_CREATED)


@api_view(["GET", "PATCH", "DELETE"])
def alert_detail(request, alert_id):
    alert = services.get_alert(request.user, alert_id)
    if request.method == "GET":
        return Response(AlertSerializer(alert).data)
    if request.method == "DELETE":
        alert.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)
    serializer = AlertSerializer(alert, data=request.data, partial=True)
    serializer.is_valid(raise_exception=True)
    data = {k: v for k, v in serializer.validated_data.items() if k not in ("query", "connection_id")}
    return Response(AlertSerializer(services.update_alert(alert, data)).data)


@api_view(["POST"])
def alert_check(request, alert_id):
    """Check now and show the result, without sending a notification."""
    alert = services.check_alert(services.get_alert(request.user, alert_id), notify=False)
    return Response(AlertSerializer(alert).data)
