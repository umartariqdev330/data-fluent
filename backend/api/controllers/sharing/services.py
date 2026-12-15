"""Share links: anyone with the link can download one answer's PDF/Excel report until it expires.

Only a hash of the link token is stored. Links can be revoked, and stop working when the
answer or its conversation is deleted.
"""

import hashlib
import secrets
from datetime import timedelta

from bson import ObjectId
from django.conf import settings
from django.utils import timezone
from rest_framework import status

from api.controllers.chatbot.excel_report import ReportContent, build_excel
from api.controllers.chatbot.pdf_report import build_pdf
from api.controllers.chatbot.services import get_user_message_with_result
from api.controllers.connections.security import log_audit_event
from api.errors import AppError
from database.models import ShareLink

FORMATS = {
    "pdf": ("pdf", "application/pdf"),
    "excel": ("xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"),
}


def _hash(token):
    return hashlib.sha256(token.encode()).hexdigest()


def create_link(user, message_id, file_format="pdf", days=7):
    message = get_user_message_with_result(user, message_id)
    days = max(1, min(int(days), settings.SHARE_LINK_MAX_DAYS))
    token = secrets.token_urlsafe(24)
    link = ShareLink.objects.create(
        user=user,
        message=message,
        token_hash=_hash(token),
        file_format=file_format,
        expires_at=timezone.now() + timedelta(days=days),
    )
    log_audit_event(user, "share_link_created", "message", message.pk, details={"days": days, "format": file_format})
    return link, token


def list_links(user):
    return ShareLink.objects.filter(user=user, revoked=False, expires_at__gt=timezone.now()).select_related("message")


def revoke_link(user, link_id):
    if not ObjectId.is_valid(str(link_id)):
        raise AppError("Link not found.", status.HTTP_404_NOT_FOUND)
    updated = ShareLink.objects.filter(pk=ObjectId(str(link_id)), user=user).update(revoked=True)
    if not updated:
        raise AppError("Link not found.", status.HTTP_404_NOT_FOUND)


def open_link(token):
    """(file name, bytes, content type) for a valid link; the same 404 for anything else."""
    gone = AppError("This link is invalid or has expired.", status.HTTP_404_NOT_FOUND)
    link = ShareLink.objects.filter(token_hash=_hash(token or "")).select_related("message__conversation").first()
    if link is None or link.revoked or link.expires_at <= timezone.now() or not link.message.result:
        raise gone
    content = ReportContent.from_message(link.message)
    extension, content_type = FORMATS.get(link.file_format, FORMATS["pdf"])
    data = build_pdf(content) if extension == "pdf" else build_excel(content)
    ShareLink.objects.filter(pk=link.pk).update(downloads=link.downloads + 1)
    from api.brand import report_filename

    return report_filename(content.file_stamp(), extension), data, content_type
