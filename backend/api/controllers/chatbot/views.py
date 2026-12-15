from django.http import HttpResponse
from rest_framework import status
from rest_framework.decorators import api_view, throttle_classes
from rest_framework.response import Response
from rest_framework.throttling import UserRateThrottle

from database.serializers import (
    ChatRequestSerializer,
    ConversationDetailSerializer,
    ConversationSerializer,
    FeedbackRequestSerializer,
    MessageSerializer,
)

from . import services
from .excel_report import build_report
from .pdf_report import build_report_pdf

EXPORT_TYPES = {
    "excel": ("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", build_report),
    "pdf": ("application/pdf", build_report_pdf),
}


class ChatThrottle(UserRateThrottle):
    scope = "chat"


@api_view(["POST"])
@throttle_classes([ChatThrottle])
def send_message(request):
    serializer = ChatRequestSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    data = serializer.validated_data
    conversation, user_message, reply = services.handle_message(
        request.user,
        data["connection_id"],
        data.get("conversation_id"),
        data["message"],
        data["ai_insights"],
        language=data["language"],
    )
    return Response({
        "conversation": ConversationSerializer(conversation).data,
        "user_message": MessageSerializer(user_message).data,
        "reply": MessageSerializer(reply).data,
    })


@api_view(["GET"])
def conversation_list(request):
    conversations = services.list_user_conversations(request.user)
    return Response(ConversationSerializer(conversations, many=True).data)


@api_view(["GET", "DELETE"])
def conversation_detail(request, conversation_id):
    conversation = services.get_user_conversation(request.user, conversation_id)
    if request.method == "DELETE":
        services.delete_conversation(conversation)
        return Response(status=status.HTTP_204_NO_CONTENT)
    return Response(ConversationDetailSerializer(conversation).data)


@api_view(["GET"])
def export_message(request, message_id):
    """Download one answer's results as a branded Excel (default) or PDF report (?type=pdf).

    (Not `?format=`: DRF reserves that parameter for choosing a response renderer.)
    """
    message = services.get_user_message_with_result(request.user, message_id)
    content_type, builder = EXPORT_TYPES.get(request.query_params.get("type", "excel"), EXPORT_TYPES["excel"])
    filename, content = builder(message)
    response = HttpResponse(content, content_type=content_type)
    response["Content-Disposition"] = f'attachment; filename="{filename}"'
    response["Access-Control-Expose-Headers"] = "Content-Disposition"
    return response


@api_view(["POST"])
def message_feedback(request, message_id):
    serializer = FeedbackRequestSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    message = services.set_feedback(
        request.user, message_id, serializer.validated_data["value"], serializer.validated_data["comment"]
    )
    return Response({"feedback": message.feedback})


