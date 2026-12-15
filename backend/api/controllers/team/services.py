"""Teams: an owner shares all their databases with invited people, each with a role.

admin   - ask questions, create reports/alerts/pins, and edit or delete the owner's databases
analyst - ask questions and create reports/alerts/pins
viewer  - ask questions only

Invitations are matched by email, so someone can be invited before they sign up.
Credentials are never shown to anyone (the API never returns them).
"""

from bson import ObjectId
from django.utils import timezone
from rest_framework import status

from api.controllers.connections.security import log_audit_event
from api.controllers.notifications import services as notifications
from api.errors import AppError
from database.models import TeamMember, User

MAX_MEMBERS = 50


def my_team(owner):
    return TeamMember.objects.filter(owner=owner).select_related("member")


def my_memberships(user):
    """Teams the user belongs to, and pending invitations for their email."""
    active = TeamMember.objects.filter(member=user, status="active").select_related("owner")
    pending = TeamMember.objects.filter(email=user.email, status="pending").select_related("owner")
    return list(active), list(pending)


def invite(owner, email, role):
    email = email.strip().lower()
    if email == owner.email:
        raise AppError("You can't invite yourself.")
    if TeamMember.objects.filter(owner=owner, email=email).exists():
        raise AppError("This person is already in your team or has a pending invitation.")
    if TeamMember.objects.filter(owner=owner).count() >= MAX_MEMBERS:
        raise AppError(f"A team can have at most {MAX_MEMBERS} members.")
    invitation = TeamMember.objects.create(owner=owner, email=email, role=role)
    inviter = owner.name or owner.email
    from api.brand import APP_NAME

    body = f"{inviter} invited you to their {APP_NAME} team as {role}. Open {APP_NAME} > Settings > Team to accept."
    existing = User.objects.filter(email=email, is_active=True).first()
    if existing:
        notifications.notify(existing, "team", f"Team invitation from {inviter}", body, "team", invitation.pk,
                             email=email)
    else:
        notifications.send_email(email, f"{inviter} invited you to {APP_NAME}", body + "\n\nSign up with this email address.")
    log_audit_event(owner, "team_invite_sent", "team", invitation.pk, details={"email": email, "role": role})
    return invitation


def respond(user, invitation_id, accept):
    invitation = _get(invitation_id, email=user.email, status_value="pending")
    if not accept:
        invitation.delete()
        return None
    invitation.member = user
    invitation.status = "active"
    invitation.joined_at = timezone.now()
    invitation.save(update_fields=["member", "status", "joined_at"])
    notifications.notify(
        invitation.owner, "team", f"{user.name or user.email} joined your team", f"Role: {invitation.role}.", "team",
        invitation.pk,
    )
    return invitation


def change_role(owner, member_id, role):
    entry = _get(member_id, owner=owner)
    entry.role = role
    entry.save(update_fields=["role"])
    log_audit_event(owner, "team_role_changed", "team", entry.pk, details={"email": entry.email, "role": role})
    return entry


def remove(user, member_id):
    """The owner removes someone, or a member leaves a team."""
    if not ObjectId.is_valid(str(member_id)):
        raise AppError("Team member not found.", status.HTTP_404_NOT_FOUND)
    entry = TeamMember.objects.filter(pk=ObjectId(str(member_id))).select_related("owner").first()
    if entry is None or user.pk not in (entry.owner_id, entry.member_id):
        raise AppError("Team member not found.", status.HTTP_404_NOT_FOUND)
    log_audit_event(entry.owner, "team_member_removed", "team", entry.pk, details={"email": entry.email})
    entry.delete()


def _get(entry_id, owner=None, email=None, status_value=None):
    if not ObjectId.is_valid(str(entry_id)):
        raise AppError("Team member not found.", status.HTTP_404_NOT_FOUND)
    filters = {"pk": ObjectId(str(entry_id))}
    if owner is not None:
        filters["owner"] = owner
    if email is not None:
        filters["email"] = email
    if status_value is not None:
        filters["status"] = status_value
    entry = TeamMember.objects.filter(**filters).select_related("owner").first()
    if entry is None:
        raise AppError("Team member not found.", status.HTTP_404_NOT_FOUND)
    return entry
