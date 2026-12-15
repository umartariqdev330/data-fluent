"""Report files: encrypted at rest (see api.encrypted_files) and deleted after REPORT_RETENTION_DAYS."""

from datetime import timedelta

from django.conf import settings
from django.utils import timezone

from api.encrypted_files import reports as _store

save = _store.save
read = _store.read
delete = _store.delete


def delete_expired():
    """Remove report files older than the retention period. Returns how many were removed."""
    from database.models import ReportExecution

    cutoff = timezone.now() - timedelta(days=settings.REPORT_RETENTION_DAYS)
    removed = 0
    for execution in ReportExecution.objects.filter(started_at__lt=cutoff).exclude(file_path=""):
        delete(execution.file_path)
        execution.file_path = ""
        execution.save(update_fields=["file_path"])
        removed += 1
    return removed
