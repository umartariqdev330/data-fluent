from rest_framework import serializers

from database.models import Conversation, Message


LANGUAGES = ["en", "ur", "roman_ur"]


class ChatRequestSerializer(serializers.Serializer):
    connection_id = serializers.CharField()
    # Opt-in: let the AI write insights from a statistical summary of the result (never raw rows).
    ai_insights = serializers.BooleanField(required=False, default=False)
    conversation_id = serializers.CharField(required=False, allow_null=True, allow_blank=True)
    message = serializers.CharField(max_length=2000, trim_whitespace=True)
    # Language of the assistant's wording (queries are unaffected).
    language = serializers.ChoiceField(choices=LANGUAGES, required=False, default="en")


class FeedbackRequestSerializer(serializers.Serializer):
    value = serializers.ChoiceField(choices=["up", "down", ""], allow_blank=True)
    comment = serializers.CharField(max_length=1000, required=False, allow_blank=True, default="")


class MessageSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    visuals = serializers.SerializerMethodField()

    class Meta:
        model = Message
        fields = ["_id", "role", "content", "status", "query", "result", "insights", "visuals",
                  "feedback", "created_at"]

    def get_visuals(self, obj):
        # Charts are derived from the stored result on the server; nothing is sent to the AI.
        from api.controllers.chatbot.insights import build_visuals

        return build_visuals(obj.result) if obj.result else []


class ConversationSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    connection_id = serializers.SerializerMethodField()

    class Meta:
        model = Conversation
        fields = ["_id", "title", "connection_id", "connection_name", "db_type", "created_at", "updated_at"]

    def get_connection_id(self, obj):
        return str(obj.connection_id) if obj.connection_id else None


class ConversationDetailSerializer(ConversationSerializer):
    messages = MessageSerializer(many=True, read_only=True)

    class Meta(ConversationSerializer.Meta):
        fields = ConversationSerializer.Meta.fields + ["messages"]
