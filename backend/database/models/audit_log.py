from django.db import models


class AuditLog(models.Model):
    user = models.ForeignKey(
        "database.User", on_delete=models.CASCADE, null=True, blank=True, related_name="audit_logs"
    )
    action = models.CharField(max_length=64)  # e.g. connection_create, query_execute, report_run
    resource_type = models.CharField(max_length=64)  # connection, query, report, auth
    resource_id = models.CharField(max_length=64, blank=True)
    status = models.CharField(max_length=32, default="success")  # success, failure, denied
    ip_address = models.CharField(max_length=64, blank=True)
    # Masked metadata only; never passwords, tokens, or query row results
    details = models.JSONField(default=dict, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "audit_logs"
        ordering = ["-created_at"]
