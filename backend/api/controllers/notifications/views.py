from rest_framework import serializers
from rest_framework.decorators import api_view
from rest_framework.response import Response

from database.models import Notification

from . import services


class NotificationSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)

    class Meta:
        model = Notification
        fields = ["_id", "kind", "title", "body", "link_type", "link_id", "read", "created_at"]


@api_view(["GET"])
def notification_list(request):
    items, unread = services.list_notifications(request.user)
    return Response({"unread": unread, "items": NotificationSerializer(items, many=True).data})


@api_view(["GET"])
def unread_count(request):
    _, unread = services.list_notifications(request.user, limit=0)
    return Response({"unread": unread})


@api_view(["POST"])
def mark_read(request):
    """Mark the given notification ids as read, or all of them when no ids are sent."""
    ids = request.data.get("ids") or []
    if not isinstance(ids, list):
        ids = []
    updated = services.mark_read(request.user, [str(i) for i in ids][:500])
    return Response({"updated": updated})
