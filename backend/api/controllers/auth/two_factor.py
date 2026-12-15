"""Two-factor sign-in with an authenticator app (TOTP), plus one-time recovery codes.

Sign-in with 2FA on: /login returns a short-lived challenge instead of a session token, and
/2fa/verify exchanges the challenge and a 6-digit (or recovery) code for the token.
"""

import hashlib
import hmac
import secrets
from datetime import timedelta

import pyotp
from django.utils import timezone
from rest_framework import status

from api.brand import APP_NAME
from api.controllers.connections.security import decrypt_secret, encrypt_secret, log_audit_event
from api.errors import AppError
from database.models import LoginChallenge

CHALLENGE_MINUTES = 5
MAX_ATTEMPTS = 5
RECOVERY_CODES = 8


def _hash(value):
    return hashlib.sha256(value.encode()).hexdigest()


def start_setup(user):
    """A new secret to add to an authenticator app. It only takes effect after `enable`."""
    secret = pyotp.random_base32()
    user.two_factor_pending_secret = encrypt_secret(secret)
    user.save(update_fields=["two_factor_pending_secret"])
    uri = pyotp.TOTP(secret).provisioning_uri(name=user.email, issuer_name=APP_NAME)
    return {"secret": secret, "otpauth_url": uri}


def enable(user, code):
    secret = decrypt_secret(user.two_factor_pending_secret)
    if not secret:
        raise AppError("Start the setup again.")
    if not pyotp.TOTP(secret).verify(_digits(code), valid_window=1):
        raise AppError("That code is not correct. Check the time on your phone and try again.")
    codes = _new_recovery_codes()
    user.two_factor_secret = user.two_factor_pending_secret
    user.two_factor_pending_secret = ""
    user.two_factor_enabled = True
    user.recovery_code_hashes = [_hash(c) for c in codes]
    user.save(update_fields=["two_factor_secret", "two_factor_pending_secret", "two_factor_enabled",
                             "recovery_code_hashes"])
    log_audit_event(user, "two_factor_enabled", "account", user.pk)
    return codes


def disable(user, password, code):
    if not user.check_password(password):
        raise AppError("Your password is not correct.")
    if not check_code(user, code):
        raise AppError("That code is not correct.")
    user.two_factor_enabled = False
    user.two_factor_secret = user.two_factor_pending_secret = ""
    user.recovery_code_hashes = []
    user.save(update_fields=["two_factor_enabled", "two_factor_secret", "two_factor_pending_secret",
                             "recovery_code_hashes"])
    log_audit_event(user, "two_factor_disabled", "account", user.pk)


def regenerate_recovery_codes(user, code):
    if not check_code(user, code, allow_recovery=False):
        raise AppError("That code is not correct.")
    codes = _new_recovery_codes()
    user.recovery_code_hashes = [_hash(c) for c in codes]
    user.save(update_fields=["recovery_code_hashes"])
    return codes


def create_challenge(user, device=""):
    token = secrets.token_urlsafe(32)
    LoginChallenge.objects.filter(user=user, expires_at__lte=timezone.now()).delete()
    LoginChallenge.objects.create(
        user=user,
        token_hash=_hash(token),
        device=device,
        expires_at=timezone.now() + timedelta(minutes=CHALLENGE_MINUTES),
    )
    return token


def verify_challenge(challenge_token, code):
    """The user for a valid challenge and code (the challenge is used up), or an error."""
    invalid = AppError("That code is not correct or the sign-in expired. Sign in again.", status.HTTP_401_UNAUTHORIZED)
    challenge = LoginChallenge.objects.filter(token_hash=_hash(challenge_token or "")).select_related("user").first()
    if challenge is None or challenge.expires_at <= timezone.now() or challenge.attempts >= MAX_ATTEMPTS:
        raise invalid
    user = challenge.user
    if not user.is_active or not check_code(user, code):
        challenge.attempts += 1
        challenge.save(update_fields=["attempts"])
        raise AppError("That code is not correct.", status.HTTP_401_UNAUTHORIZED)
    device = challenge.device
    challenge.delete()
    return user, device


def check_code(user, code, allow_recovery=True):
    """A current authenticator code, or (once only) a recovery code."""
    secret = decrypt_secret(user.two_factor_secret)
    if secret and pyotp.TOTP(secret).verify(_digits(code), valid_window=1):
        return True
    if allow_recovery:
        hashed = _hash(_recovery_form(code))
        for stored in list(user.recovery_code_hashes or []):
            if hmac.compare_digest(stored, hashed):
                user.recovery_code_hashes = [h for h in user.recovery_code_hashes if h != stored]
                user.save(update_fields=["recovery_code_hashes"])
                return True
    return False


def _new_recovery_codes():
    return [f"{secrets.token_hex(2)}-{secrets.token_hex(2)}" for _ in range(RECOVERY_CODES)]


def _digits(code):
    return "".join(ch for ch in str(code) if ch.isdigit())


def _recovery_form(code):
    return str(code).strip().lower()
