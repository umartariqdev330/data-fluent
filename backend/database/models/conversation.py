from django.db import models


class Conversation(models.Model):
    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="conversations")
    # Kept as history even if the connection is later deleted.
    connection = models.ForeignKey(
        "database.DatabaseConnection", on_delete=models.SET_NULL, null=True, related_name="conversations"
    )
    connection_name = models.CharField(max_length=100)
    db_type = models.CharField(max_length=20)
    title = models.CharField(max_length=200)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = "conversations"
        ordering = ["-updated_at"]
