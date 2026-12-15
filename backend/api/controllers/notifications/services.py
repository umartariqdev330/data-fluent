import logging

from bson import ObjectId
from django.conf import settings
from django.core.mail import EmailMessage

from api.brand import APP_NAME
from database.models import Notification

logger = logging.getLogger(__name__)


def notify(user, kind, title, body="", link_type="", link_id="", email=None, attachment=None):
    """Create an in-app notification, and optionally email it (with an optional attachment).

    `attachment` is (file name, bytes, content type). Email failures are logged, never raised.
    """
    notification = Notification.objects.create(
        user=user, kind=kind, title=title[:200], body=body, link_type=link_type, link_id=str(link_id or "")
    )
    if email:
        send_email(email, title, body, attachment)
    return notification


def send_email(to, subject, body, attachment=None):
    try:
        message = EmailMessage(
            subject=f"{APP_NAME}: {subject}",
            body=f"{body}\n\n— {APP_NAME}",
            from_email=settings.DEFAULT_FROM_EMAIL,
            to=[to],
        )
        if attachment:
            message.attach(*attachment)
        message.send(fail_silently=False)
        return True
    except Exception:
        logger.exception("Could not send notification email")
        return False


def list_notifications(user, limit=50):
    items = list(Notification.objects.filter(user=user)[:limit])
    unread = Notification.objects.filter(user=user, read=False).count()
    return items, unread


def mark_read(user, ids=None):
    queryset = Notification.objects.filter(user=user, read=False)
    if ids:
        queryset = queryset.filter(pk__in=[ObjectId(i) for i in ids if ObjectId.is_valid(str(i))])
    return queryset.update(read=True)
