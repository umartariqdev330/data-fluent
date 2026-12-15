from rest_framework.authentication import BaseAuthentication, get_authorization_header
from rest_framework.exceptions import AuthenticationFailed

from api.controllers.auth.services import get_user_for_token


class BearerTokenAuthentication(BaseAuthentication):
    """Reads `Authorization: Bearer <token>` and resolves the token's user."""

    keyword = b"bearer"

    def authenticate(self, request):
        parts = get_authorization_header(request).split()
        if not parts or parts[0].lower() != self.keyword:
            return None
        if len(parts) != 2:
            raise AuthenticationFailed("Invalid authorization header.")

        token = parts[1].decode(errors="ignore")
        user = get_user_for_token(token)
        if user is None:
            raise AuthenticationFailed("Invalid or expired token.")
        return user, token

    def authenticate_header(self, request):
        return "Bearer"
