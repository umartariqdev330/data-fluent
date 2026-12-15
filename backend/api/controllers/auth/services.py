import hashlib
import hmac
import logging
import secrets
from datetime import timedelta

from bson import ObjectId
from django.conf import settings
from django.core.mail import send_mail
from django.utils import timezone
from rest_framework import status

from api.brand import APP_NAME
from api.errors import AppError
from database.models import AuthToken, PasswordResetCode, User

logger = logging.getLogger(__name__)

RESET_CODE_MINUTES = 15
RESET_MAX_ATTEMPTS = 5


def _hash_token(token):
    return hashlib.sha256(token.encode()).hexdigest()


def register_user(email, password, name=""):
    return User.objects.create_user(email=email, password=password, name=name)


def authenticate_user(email, password):
    """Return the active user for these credentials, or None."""
    user = User.objects.filter(email=email.lower()).first()
    if user is None:
        # Hash anyway so response time doesn't reveal whether the email exists.
        User().set_password(password)
        return None
    if not user.is_active or not user.check_password(password):
        return None
    return user


def issue_token(user, user_agent=""):
    """Create a new session token. The raw token is returned once and only its hash is stored."""
    token = secrets.token_urlsafe(32)
    AuthToken.objects.create(
        user=user,
        key_hash=_hash_token(token),
        device=describe_device(user_agent),
        expires_at=timezone.now() + timedelta(hours=settings.AUTH_TOKEN_TTL_HOURS),
    )
    user.last_login = timezone.now()
    user.save(update_fields=["last_login"])
    return token


def get_user_for_token(token):
    record = AuthToken.objects.filter(key_hash=_hash_token(token)).select_related("user").first()
    if record is None:
        return None
    if record.expires_at <= timezone.now():
        record.delete()
        return None
    return record.user if record.user.is_active else None


def revoke_token(token):
    AuthToken.objects.filter(key_hash=_hash_token(token)).delete()


def revoke_all_tokens(user):
    AuthToken.objects.filter(user=user).delete()


def request_password_reset(email):
    """Email a 6-digit reset code. Does nothing for unknown emails (no account enumeration)."""
    user = User.objects.filter(email=email.lower(), is_active=True).first()
    if user is None:
        return
    PasswordResetCode.objects.filter(user=user).delete()  # only the newest code is valid
    code = f"{secrets.randbelow(1_000_000):06d}"
    PasswordResetCode.objects.create(
        user=user,
        code_hash=_hash_token(code),
        expires_at=timezone.now() + timedelta(minutes=RESET_CODE_MINUTES),
    )
    try:
        send_mail(
            subject=f"Your {APP_NAME} password reset code",
            message=(
                f"Hi {user.name or 'there'},\n\n"
                f"Your {APP_NAME} password reset code is {code}. It expires in {RESET_CODE_MINUTES} minutes.\n\n"
                "If you did not ask to reset your password, you can ignore this email."
            ),
            from_email=settings.DEFAULT_FROM_EMAIL,
            recipient_list=[user.email],
        )
    except Exception:
        logger.exception("Could not send the password reset email")
        raise AppError(
            "We couldn't send the email right now. Please try again later.", status.HTTP_503_SERVICE_UNAVAILABLE
        ) from None


def confirm_password_reset(email, code, new_password):
    """Check the code and set the new password. Signs the user out everywhere."""
    invalid = AppError("That code is invalid or has expired. Request a new one.")
    user = User.objects.filter(email=email.lower(), is_active=True).first()
    record = PasswordResetCode.objects.filter(user=user, used=False).first() if user else None
    if record is None or record.expires_at <= timezone.now() or record.attempts >= RESET_MAX_ATTEMPTS:
        raise invalid
    if not hmac.compare_digest(record.code_hash, _hash_token(code)):
        record.attempts += 1
        record.save(update_fields=["attempts"])
        raise invalid

    user.set_password(new_password)
    user.save(update_fields=["password"])
    record.used = True
    record.save(update_fields=["used"])
    revoke_all_tokens(user)


def describe_device(user_agent):
    """A short, human-readable client description such as "Chrome on Windows"."""
    ua = user_agent or ""
    browser = next((name for key, name in [("Edg/", "Edge"), ("OPR/", "Opera"), ("Chrome/", "Chrome"),
                                            ("Firefox/", "Firefox"), ("Safari/", "Safari"), ("Dart/", f"{APP_NAME} app")]
                    if key in ua), "Unknown app")
    system = next((name for key, name in [("Windows", "Windows"), ("Android", "Android"), ("iPhone", "iPhone"),
                                           ("iPad", "iPad"), ("Mac OS", "macOS"), ("Linux", "Linux")]
                   if key in ua), "")
    return f"{browser} on {system}" if system else browser


def update_profile(user, data):
    for field, value in data.items():
        setattr(user, field, value)
    user.save(update_fields=list(data))
    return user


def change_password(user, current_password, new_password, current_token):
    """Set a new password and sign out every other session (the current one stays signed in)."""
    if not user.check_password(current_password):
        raise AppError("Your current password is not correct.")
    user.set_password(new_password)
    user.save(update_fields=["password"])
    AuthToken.objects.filter(user=user).exclude(key_hash=_hash_token(current_token)).delete()


def list_sessions(user, current_token):
    current = _hash_token(current_token)
    sessions = AuthToken.objects.filter(user=user, expires_at__gt=timezone.now()).order_by("-created_at")
    return [
        {"pk": s.pk, "device": s.device or "Unknown device", "created_at": s.created_at,
         "expires_at": s.expires_at, "current": s.key_hash == current}
        for s in sessions
    ]


def revoke_session(user, session_id, current_token):
    if not ObjectId.is_valid(str(session_id)):
        raise AppError("Session not found.", status.HTTP_404_NOT_FOUND)
    session = AuthToken.objects.filter(pk=ObjectId(str(session_id)), user=user).first()
    if session is None:
        raise AppError("Session not found.", status.HTTP_404_NOT_FOUND)
    if session.key_hash == _hash_token(current_token):
        raise AppError("Use Log out to end the session you're using now.")
    session.delete()


def revoke_other_sessions(user, current_token):
    AuthToken.objects.filter(user=user).exclude(key_hash=_hash_token(current_token)).delete()


def delete_account(user, password):
    """Permanently delete the user and everything they own (connections, chats, sessions)."""
    if not user.check_password(password):
        raise AppError("Your password is not correct.")
    user.delete()
