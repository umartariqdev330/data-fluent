from django.http import HttpResponse
from rest_framework import serializers, status
from rest_framework.decorators import api_view, authentication_classes, permission_classes, throttle_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import AnonRateThrottle

from database.models import ShareLink

from . import services


class ShareThrottle(AnonRateThrottle):
    scope = "share"


class ShareRequestSerializer(serializers.Serializer):
    format = serializers.ChoiceField(choices=list(services.FORMATS), default="pdf")
    days = serializers.IntegerField(min_value=1, max_value=365, default=7)


class ShareLinkSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    message_id = serializers.CharField(read_only=True)

    class Meta:
        model = ShareLink
        fields = ["_id", "message_id", "file_format", "expires_at", "downloads", "created_at"]


@api_view(["POST"])
def create_link(request, message_id):
    serializer = ShareRequestSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    link, token = services.create_link(
        request.user, message_id, serializer.validated_data["format"], serializer.validated_data["days"]
    )
    url = request.build_absolute_uri(f"/api/share/{token}/")
    return Response({**ShareLinkSerializer(link).data, "url": url}, status=status.HTTP_201_CREATED)


@api_view(["GET"])
def link_list(request):
    return Response(ShareLinkSerializer(services.list_links(request.user), many=True).data)


@api_view(["DELETE"])
def revoke_link(request, link_id):
    services.revoke_link(request.user, link_id)
    return Response(status=status.HTTP_204_NO_CONTENT)


@api_view(["GET"])
@authentication_classes([])
@permission_classes([AllowAny])
@throttle_classes([ShareThrottle])
def open_link(request, token):
    """Public: download the shared report (no sign-in)."""
    file_name, data, content_type = services.open_link(token)
    response = HttpResponse(data, content_type=content_type)
    response["Content-Disposition"] = f'attachment; filename="{file_name}"'
    response["Cache-Control"] = "no-store"
    response["X-Robots-Tag"] = "noindex"
    return response
