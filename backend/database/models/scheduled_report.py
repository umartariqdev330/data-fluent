from django.db import models


class ReportFrequency(models.TextChoices):
    DAILY = "daily", "Daily"
    WEEKLY = "weekly", "Weekly"
    MONTHLY = "monthly", "Monthly"


class ReportFormat(models.TextChoices):
    CSV = "csv", "CSV"
    JSON = "json", "JSON"
    EXCEL = "excel", "Excel"
    PDF = "pdf", "PDF"


class ScheduledReport(models.Model):
    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="scheduled_reports")
    name = models.CharField(max_length=150)
    description = models.TextField(blank=True, default="")
    connection = models.ForeignKey(
        "database.DatabaseConnection", on_delete=models.SET_NULL, null=True, blank=True, related_name="reports"
    )
    connection_name = models.CharField(max_length=100, blank=True)
    db_type = models.CharField(max_length=20, blank=True)
    query = models.TextField()
    frequency = models.CharField(max_length=20, choices=ReportFrequency.choices, default=ReportFrequency.DAILY)
    execution_time = models.CharField(max_length=10, default="09:00")  # HH:MM
    timezone = models.CharField(max_length=50, default="UTC")
    output_format = models.CharField(max_length=10, choices=ReportFormat.choices, default=ReportFormat.CSV)
    delivery_channel = models.CharField(max_length=30, default="in_app", blank=True)  # in_app
    recipient_email = models.EmailField(blank=True, default="")
    is_enabled = models.BooleanField(default=True)
    last_run_at = models.DateTimeField(null=True, blank=True)
    next_run_at = models.DateTimeField(null=True, blank=True)
    last_run_status = models.CharField(max_length=20, blank=True)  # ok, error
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = "scheduled_reports"
        ordering = ["-updated_at"]
