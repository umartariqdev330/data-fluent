from rest_framework import serializers, status
from rest_framework.decorators import api_view
from rest_framework.response import Response

from database.models import TeamMember, TeamRole

from . import services


class TeamMemberSerializer(serializers.ModelSerializer):
    _id = serializers.CharField(source="pk", read_only=True)
    name = serializers.SerializerMethodField()
    owner_name = serializers.SerializerMethodField()
    owner_email = serializers.SerializerMethodField()

    class Meta:
        model = TeamMember
        fields = ["_id", "email", "name", "role", "status", "owner_name", "owner_email", "invited_at", "joined_at"]

    def get_name(self, obj):
        return obj.member.name if obj.member_id else ""

    def get_owner_name(self, obj):
        return obj.owner.name or obj.owner.email

    def get_owner_email(self, obj):
        return obj.owner.email


class InviteSerializer(serializers.Serializer):
    email = serializers.EmailField()
    role = serializers.ChoiceField(choices=TeamRole.choices, default=TeamRole.VIEWER)


class RoleSerializer(serializers.Serializer):
    role = serializers.ChoiceField(choices=TeamRole.choices)


@api_view(["GET", "POST"])
def team(request):
    """GET: my team (people I share with), the teams I'm in, and invitations for me. POST: invite someone."""
    if request.method == "POST":
        serializer = InviteSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        entry = services.invite(request.user, **serializer.validated_data)
        return Response(TeamMemberSerializer(entry).data, status=status.HTTP_201_CREATED)
    active, pending = services.my_memberships(request.user)
    return Response({
        "members": TeamMemberSerializer(services.my_team(request.user), many=True).data,
        "memberships": TeamMemberSerializer(active, many=True).data,
        "invitations": TeamMemberSerializer(pending, many=True).data,
    })


@api_view(["PATCH", "DELETE"])
def member_detail(request, member_id):
    if request.method == "DELETE":
        services.remove(request.user, member_id)
        return Response(status=status.HTTP_204_NO_CONTENT)
    serializer = RoleSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    entry = services.change_role(request.user, member_id, serializer.validated_data["role"])
    return Response(TeamMemberSerializer(entry).data)


@api_view(["POST"])
def accept_invitation(request, member_id):
    entry = services.respond(request.user, member_id, accept=True)
    return Response(TeamMemberSerializer(entry).data)


@api_view(["POST"])
def decline_invitation(request, member_id):
    services.respond(request.user, member_id, accept=False)
    return Response(status=status.HTTP_204_NO_CONTENT)
