from django.conf import settings

from database.models import Feedback

APP_VERSION = "1.0.0"


def app_config():
    """Non-secret details the app shows in Settings (never keys or credentials)."""
    return {
        "version": APP_VERSION,
        "llm_model": settings.LLM_MODEL,
        "ai_configured": bool(settings.OPENAI_API_KEY),
        "support_email": settings.SUPPORT_EMAIL,
    }


def send_feedback(user, message):
    return Feedback.objects.create(user=user, message=message)
