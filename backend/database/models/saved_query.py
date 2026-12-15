from django.db import models


class SavedQuery(models.Model):
    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="saved_queries")
    connection = models.ForeignKey(
        "database.DatabaseConnection", on_delete=models.SET_NULL, null=True, blank=True, related_name="saved_queries"
    )
    title = models.CharField(max_length=200)
    query = models.TextField()
    db_type = models.CharField(max_length=20)
    explanation = models.TextField(blank=True)
    tags = models.JSONField(default=list, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = "saved_queries"
        ordering = ["-updated_at"]
