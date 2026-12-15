from django.db import models


class ImportedSchema(models.Model):
    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="imported_schemas")
    name = models.CharField(max_length=120)
    db_type = models.CharField(max_length=20)
    schema_data = models.JSONField(default=dict)
    description = models.TextField(blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = "imported_schemas"
        ordering = ["-created_at"]
