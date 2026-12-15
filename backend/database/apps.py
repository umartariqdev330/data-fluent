from django.apps import AppConfig
from django.db.models.signals import post_delete


class DatabaseConfig(AppConfig):
    name = "database"
    default_auto_field = "django_mongodb_backend.fields.ObjectIdAutoField"

    def ready(self):
        from api.controllers.reports import scheduler

        from .models import DatabaseConnection, ReportExecution

        # Deleting a run or an uploaded-file connection (directly, or with its report or account)
        # also deletes its encrypted file.
        post_delete.connect(_delete_report_file, sender=ReportExecution, dispatch_uid="delete_report_file")
        post_delete.connect(_delete_uploaded_file, sender=DatabaseConnection, dispatch_uid="delete_uploaded_file")
        scheduler.start_if_serving()


def _delete_report_file(sender, instance, **kwargs):
    from api.controllers.reports import storage

    if instance.file_path:
        storage.delete(instance.file_path)


def _delete_uploaded_file(sender, instance, **kwargs):
    from api.encrypted_files import uploads

    if instance.stored_file:
        uploads.delete(instance.stored_file)
