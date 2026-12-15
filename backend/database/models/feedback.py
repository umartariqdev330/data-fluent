from django.db import models


class Feedback(models.Model):
    """In-app feedback sent from Settings."""

    user = models.ForeignKey("database.User", on_delete=models.SET_NULL, null=True, related_name="feedback")
    message = models.TextField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "feedback"
        ordering = ["-created_at"]
