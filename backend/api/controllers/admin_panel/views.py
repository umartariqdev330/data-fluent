from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import BasePermission, IsAuthenticated
from rest_framework.response import Response

from api.brand import APP_NAME

from . import services


class IsStaff(BasePermission):
    message = f"Only {APP_NAME} administrators can open the admin panel."

    def has_permission(self, request, view):
        return bool(request.user and request.user.is_staff)


@api_view(["GET"])
@permission_classes([IsAuthenticated, IsStaff])
def overview(request):
    return Response(services.overview())


@api_view(["GET"])
@permission_classes([IsAuthenticated, IsStaff])
def user_list(request):
    return Response(services.users(request.query_params.get("search", "").strip()[:100]))


@api_view(["PATCH"])
@permission_classes([IsAuthenticated, IsStaff])
def user_detail(request, user_id):
    services.update_user(request.user, user_id, request.data)
    return Response({"ok": True})


@api_view(["GET"])
@permission_classes([IsAuthenticated, IsStaff])
def feedback(request):
    return Response(services.recent_feedback())
