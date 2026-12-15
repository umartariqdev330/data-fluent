from rest_framework import status
from rest_framework.decorators import api_view, permission_classes, throttle_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import AnonRateThrottle

from api.errors import AppError
from database.serializers import (
    ChangePasswordSerializer,
    DeleteAccountSerializer,
    SessionSerializer,
    LoginSerializer,
    PasswordResetConfirmSerializer,
    PasswordResetRequestSerializer,
    RegisterSerializer,
    UserSerializer,
)

from . import services, two_factor


class AuthThrottle(AnonRateThrottle):
    scope = "auth"


def _auth_response(user, token, status_code=status.HTTP_200_OK):
    return Response({"token": token, "user": UserSerializer(user).data}, status=status_code)


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def register(request):
    serializer = RegisterSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    user = services.register_user(**serializer.validated_data)
    return _auth_response(user, services.issue_token(user, _user_agent(request)), status.HTTP_201_CREATED)


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def login(request):
    serializer = LoginSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    user = services.authenticate_user(**serializer.validated_data)
    if user is None:
        raise AppError("Invalid email or password.", status.HTTP_401_UNAUTHORIZED)
    if user.two_factor_enabled:
        # Second step: no session yet, only a short-lived challenge for /2fa/verify.
        challenge = two_factor.create_challenge(user, _user_agent(request))
        return Response({"two_factor_required": True, "challenge": challenge})
    return _auth_response(user, services.issue_token(user, _user_agent(request)))


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def two_factor_verify(request):
    challenge = str(request.data.get("challenge", ""))
    code = str(request.data.get("code", ""))[:20]
    user, device = two_factor.verify_challenge(challenge, code)
    return _auth_response(user, services.issue_token(user, device))


@api_view(["POST"])
def two_factor_setup(request):
    if request.user.two_factor_enabled:
        raise AppError("Two-factor sign-in is already on.")
    return Response(two_factor.start_setup(request.user))


@api_view(["POST"])
def two_factor_enable(request):
    codes = two_factor.enable(request.user, str(request.data.get("code", "")))
    return Response({"recovery_codes": codes, "user": UserSerializer(request.user).data})


@api_view(["POST"])
def two_factor_disable(request):
    two_factor.disable(request.user, str(request.data.get("password", "")), str(request.data.get("code", "")))
    return Response({"user": UserSerializer(request.user).data})


@api_view(["POST"])
def two_factor_recovery_codes(request):
    codes = two_factor.regenerate_recovery_codes(request.user, str(request.data.get("code", "")))
    return Response({"recovery_codes": codes})


@api_view(["POST"])
def logout(request):
    services.revoke_token(request.auth)
    return Response(status=status.HTTP_204_NO_CONTENT)


@api_view(["GET", "PATCH", "DELETE"])
def me(request):
    if request.method == "PATCH":
        serializer = UserSerializer(request.user, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        services.update_profile(request.user, serializer.validated_data)
    elif request.method == "DELETE":
        serializer = DeleteAccountSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        services.delete_account(request.user, serializer.validated_data["password"])
        return Response(status=status.HTTP_204_NO_CONTENT)
    return Response(UserSerializer(request.user).data)


@api_view(["POST"])
def change_password(request):
    serializer = ChangePasswordSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    services.change_password(request.user, current_token=request.auth, **serializer.validated_data)
    return Response({"message": "Password changed. Other devices were signed out."})


@api_view(["GET", "DELETE"])
def sessions(request):
    """List active sessions, or sign out every other session."""
    if request.method == "DELETE":
        services.revoke_other_sessions(request.user, request.auth)
        return Response(status=status.HTTP_204_NO_CONTENT)
    return Response(SessionSerializer(services.list_sessions(request.user, request.auth), many=True).data)


@api_view(["DELETE"])
def session_detail(request, session_id):
    services.revoke_session(request.user, session_id, request.auth)
    return Response(status=status.HTTP_204_NO_CONTENT)


def _user_agent(request):
    return request.META.get("HTTP_USER_AGENT", "")[:300]


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def password_reset_request(request):
    serializer = PasswordResetRequestSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    services.request_password_reset(serializer.validated_data["email"])
    # Same response whether or not the account exists.
    return Response({"message": "If an account exists for this email, a reset code has been sent."})


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def password_reset_confirm(request):
    serializer = PasswordResetConfirmSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    services.confirm_password_reset(**serializer.validated_data)
    return Response({"message": "Your password has been reset. You can now log in."})
