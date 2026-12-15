from django.db import models


class ExecutionStatus(models.TextChoices):
    PENDING = "pending", "Pending"
    RUNNING = "running", "Running"
    COMPLETED = "completed", "Completed"
    FAILED = "failed", "Failed"


class ReportExecution(models.Model):
    report = models.ForeignKey("database.ScheduledReport", on_delete=models.CASCADE, related_name="executions")
    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="report_executions")
    status = models.CharField(max_length=20, choices=ExecutionStatus.choices, default=ExecutionStatus.PENDING)
    row_count = models.PositiveIntegerField(default=0)
    result_summary = models.JSONField(null=True, blank=True)
    file_path = models.CharField(max_length=500, blank=True)
    file_name = models.CharField(max_length=200, blank=True)
    file_size_bytes = models.PositiveIntegerField(default=0)
    error_message = models.TextField(blank=True)
    duration_ms = models.PositiveIntegerField(default=0)
    started_at = models.DateTimeField(auto_now_add=True)
    completed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        db_table = "report_executions"
        ordering = ["-started_at"]
