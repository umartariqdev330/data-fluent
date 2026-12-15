"""Numbers for the admin panel: users, activity, answer quality and AI cost.

Only counts and account details are shown; never questions, queries or results.
"""

from datetime import timedelta

from bson import ObjectId
from django.db.models import Q
from django.utils import timezone
from rest_framework import status

from api import usage
from api.controllers.connections.security import log_audit_event
from api.errors import AppError
from database.models import DatabaseConnection, Message, MessageStatus, UsageEvent, User


def overview():
    now = timezone.now()
    day_ago, week_ago, month_ago = now - timedelta(days=1), now - timedelta(days=7), now - timedelta(days=30)
    answers_week = Message.objects.filter(role="assistant", created_at__gte=week_ago)
    return {
        "users_total": User.objects.count(),
        "users_new_7d": User.objects.filter(date_joined__gte=week_ago).count(),
        "active_users_24h": len(set(UsageEvent.objects.filter(created_at__gte=day_ago).values_list("user_id", flat=True))),
        "active_users_7d": len(set(UsageEvent.objects.filter(created_at__gte=week_ago).values_list("user_id", flat=True))),
        "connections_total": DatabaseConnection.objects.count(),
        "questions_24h": UsageEvent.objects.filter(kind="question", created_at__gte=day_ago).count(),
        "questions_7d": UsageEvent.objects.filter(kind="question", created_at__gte=week_ago).count(),
        "answers_7d": answers_week.count(),
        "errors_7d": answers_week.filter(status=MessageStatus.ERROR).count(),
        "thumbs_up_30d": Message.objects.filter(feedback="up", created_at__gte=month_ago).count(),
        "thumbs_down_30d": Message.objects.filter(feedback="down", created_at__gte=month_ago).count(),
        "ai_30d": usage.summary(UsageEvent.objects.filter(created_at__gte=month_ago)),
        "daily_questions": _daily(UsageEvent.objects.filter(kind="question"), 14),
    }


def users(search="", limit=100):
    queryset = User.objects.all().order_by("-date_joined")
    if search:
        queryset = queryset.filter(Q(email__icontains=search) | Q(name__icontains=search))
    month_ago = timezone.now() - timedelta(days=30)
    rows = []
    for user in queryset[:limit]:
        events = UsageEvent.objects.filter(user=user, created_at__gte=month_ago)
        totals = usage.summary(events)
        rows.append({
            "_id": str(user.pk),
            "email": user.email,
            "name": user.name,
            "business_name": user.business_name,
            "is_active": user.is_active,
            "is_staff": user.is_staff,
            "two_factor_enabled": user.two_factor_enabled,
            "date_joined": user.date_joined,
            "last_login": user.last_login,
            "connections": DatabaseConnection.objects.filter(user=user).count(),
            "questions_30d": events.filter(kind="question").count(),
            "cost_30d": round(totals["cost_usd"], 4),
        })
    return rows


def update_user(admin, user_id, data):
    if not ObjectId.is_valid(str(user_id)):
        raise AppError("User not found.", status.HTTP_404_NOT_FOUND)
    user = User.objects.filter(pk=ObjectId(str(user_id))).first()
    if user is None:
        raise AppError("User not found.", status.HTTP_404_NOT_FOUND)
    if user.pk == admin.pk and (data.get("is_active") is False or data.get("is_staff") is False):
        raise AppError("You can't deactivate yourself or remove your own admin access.")
    changed = {}
    for field in ("is_active", "is_staff"):
        if field in data and isinstance(data[field], bool):
            setattr(user, field, data[field])
            changed[field] = data[field]
    if changed:
        user.save(update_fields=list(changed))
        if changed.get("is_active") is False:
            from database.models import AuthToken

            AuthToken.objects.filter(user=user).delete()  # sign the account out everywhere
        log_audit_event(admin, "admin_user_updated", "user", user.pk, details={"email": user.email, **changed})
    return user


def recent_feedback(limit=50):
    """Answers users rated 👎 (with their comment), so the team can see where the AI struggles."""
    items = Message.objects.filter(feedback="down").select_related("conversation__user").order_by("-created_at")[:limit]
    return [
        {
            "_id": str(m.pk),
            "user_email": m.conversation.user.email,
            "database": m.conversation.connection_name,
            "db_type": m.conversation.db_type,
            "status": m.status,
            "comment": m.feedback_comment,
            "created_at": m.created_at,
        }
        for m in items
    ]


def _daily(queryset, days):
    since = timezone.localtime().replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=days - 1)
    counts = {}
    for created in queryset.filter(created_at__gte=since).values_list("created_at", flat=True):
        day = timezone.localtime(created).date().isoformat()
        counts[day] = counts.get(day, 0) + 1
    return [
        {"date": (since + timedelta(days=i)).date().isoformat(), "count": counts.get((since + timedelta(days=i)).date().isoformat(), 0)}
        for i in range(days)
    ]
