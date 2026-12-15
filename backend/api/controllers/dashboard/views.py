from rest_framework import serializers, status
from rest_framework.decorators import api_view
from rest_framework.response import Response

from . import services


class PinSerializer(serializers.Serializer):
    message_id = serializers.CharField()
    chart_index = serializers.IntegerField(min_value=0, default=0)
    title = serializers.CharField(max_length=150, required=False, allow_blank=True, default="")


@api_view(["GET"])
def dashboard_overview(request):
    """Return aggregated live schema overview, tables, and status."""
    data = services.get_dashboard_overview(request.user)
    return Response(data)


@api_view(["GET", "POST"])
def pins(request):
    if request.method == "GET":
        return Response(services.list_pins(request.user, refresh=request.query_params.get("refresh") == "1"))
    serializer = PinSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    pin = services.create_pin(request.user, **serializer.validated_data)
    return Response({"_id": str(pin.pk), "title": pin.title}, status=status.HTTP_201_CREATED)


@api_view(["PATCH", "DELETE"])
def pin_detail(request, pin_id):
    if request.method == "DELETE":
        services.delete_pin(request.user, pin_id)
        return Response(status=status.HTTP_204_NO_CONTENT)
    position = request.data.get("position")
    if not isinstance(position, int):
        raise serializers.ValidationError({"position": "A whole number is required."})
    services.move_pin(request.user, pin_id, position)
    return Response(status=status.HTTP_204_NO_CONTENT)
