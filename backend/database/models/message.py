from django.db import models


class MessageRole(models.TextChoices):
    USER = "user", "User"
    ASSISTANT = "assistant", "Assistant"


class MessageStatus(models.TextChoices):
    OK = "ok", "OK"
    CLARIFICATION = "clarification", "Clarification"
    ERROR = "error", "Error"


class Message(models.Model):
    conversation = models.ForeignKey("database.Conversation", on_delete=models.CASCADE, related_name="messages")
    role = models.CharField(max_length=10, choices=MessageRole.choices)
    content = models.TextField()
    status = models.CharField(max_length=20, choices=MessageStatus.choices, default=MessageStatus.OK)
    # Legacy field (persona choice removed); kept for existing records only.
    assistant = models.CharField(max_length=20, blank=True)
    # Assistant messages: the validated query that was executed.
    query = models.TextField(blank=True)
    # Assistant messages: {"columns": [...], "rows": [...], "row_count": n, "truncated": bool}.
    # Shown to the owner in chat history only; never sent to the LLM.
    result = models.JSONField(null=True, blank=True)
    # Assistant messages with results: {"summary", "key_findings", "recommended_actions", "source": "ai"|"rules"}.
    insights = models.JSONField(null=True, blank=True)
    # Assistant messages: the user's rating ("up", "down" or "") and an optional comment.
    feedback = models.CharField(max_length=10, blank=True)
    feedback_comment = models.CharField(max_length=1000, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "messages"
        ordering = ["created_at"]
