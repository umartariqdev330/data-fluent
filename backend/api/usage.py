"""Counts AI usage (calls, tokens, estimated cost) per user action, for the usage screen and admin panel.

    with usage.track(user, "question") as event:
        ...  # every _call_model() inside adds its token counts
        event.ok = False  # optional: mark the action as failed

Only counts are stored: no prompts, questions or results.
"""

import contextvars
import logging
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import timedelta

from django.conf import settings
from django.db.models import Count, Sum
from django.utils import timezone

logger = logging.getLogger(__name__)

_current = contextvars.ContextVar("usage_event", default=None)


@dataclass
class _Event:
    ai_calls: int = 0
    input_tokens: int = 0
    output_tokens: int = 0
    ok: bool = True


@contextmanager
def track(user, kind):
    event = _Event()
    token = _current.set(event)
    try:
        yield event
    except Exception:
        event.ok = False
        raise
    finally:
        _current.reset(token)
        _save(user, kind, event)


def record_response(response):
    """Add one model response's token counts to the action being tracked (if any)."""
    event = _current.get()
    if event is None:
        return
    event.ai_calls += 1
    tokens = getattr(response, "usage", None)
    event.input_tokens += int(getattr(tokens, "input_tokens", 0) or 0)
    event.output_tokens += int(getattr(tokens, "output_tokens", 0) or 0)


def cost(input_tokens, output_tokens):
    return (
        input_tokens * settings.LLM_INPUT_COST_PER_MILLION + output_tokens * settings.LLM_OUTPUT_COST_PER_MILLION
    ) / 1_000_000


def summary(queryset):
    """Totals for a UsageEvent queryset."""
    totals = queryset.aggregate(
        actions=Count("id"),
        ai_calls=Sum("ai_calls"),
        input_tokens=Sum("input_tokens"),
        output_tokens=Sum("output_tokens"),
        cost_usd=Sum("cost_usd"),
    )
    return {key: (value or 0) for key, value in totals.items()}


def user_usage(user, days=30):
    """The user's own usage: totals for today and the last `days` days, and a per-day series."""
    from database.models import UsageEvent

    now = timezone.localtime()
    today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    since = today_start - timedelta(days=days - 1)
    events = UsageEvent.objects.filter(user=user, created_at__gte=since)

    per_day = {}
    by_kind = {}
    for event in events.only("kind", "created_at", "cost_usd"):
        day = timezone.localtime(event.created_at).date().isoformat()
        per_day[day] = per_day.get(day, 0) + 1
        by_kind[event.kind] = by_kind.get(event.kind, 0) + 1
    series = [
        {"date": (since + timedelta(days=i)).date().isoformat(),
         "count": per_day.get((since + timedelta(days=i)).date().isoformat(), 0)}
        for i in range(days)
    ]
    return {
        "today": summary(events.filter(created_at__gte=today_start)),
        "period": summary(events),
        "period_days": days,
        "by_kind": by_kind,
        "daily": series,
    }


def _save(user, kind, event):
    from database.models import UsageEvent

    try:
        UsageEvent.objects.create(
            user=user,
            kind=kind,
            ai_calls=event.ai_calls,
            input_tokens=event.input_tokens,
            output_tokens=event.output_tokens,
            cost_usd=round(cost(event.input_tokens, event.output_tokens), 6),
            ok=event.ok,
        )
    except Exception:
        logger.exception("Could not record usage")
