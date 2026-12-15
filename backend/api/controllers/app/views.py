from rest_framework import status
from rest_framework.decorators import api_view
from rest_framework.response import Response

from api import usage
from database.serializers import FeedbackSerializer

from . import services


@api_view(["GET"])
def config(request):
    return Response(services.app_config())


@api_view(["GET"])
def my_usage(request):
    """The signed-in user's own AI usage (counts, tokens and estimated cost)."""
    days = request.query_params.get("days", "30")
    days = int(days) if days.isdigit() and 1 <= int(days) <= 90 else 30
    return Response(usage.user_usage(request.user, days))


@api_view(["POST"])
def feedback(request):
    serializer = FeedbackSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    services.send_feedback(request.user, serializer.validated_data["message"])
    return Response({"message": "Thanks! Your feedback was sent."}, status=status.HTTP_201_CREATED)
