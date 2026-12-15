"""Consistent error responses: {"error": "<message>", "details": {...}}."""

import logging

from rest_framework import status
from rest_framework.exceptions import APIException, ValidationError
from rest_framework.response import Response


logger = logging.getLogger(__name__)


class AppError(APIException):
    """A safe, user-facing error raised from services."""

    status_code = status.HTTP_400_BAD_REQUEST
    default_detail = "Request failed."

    def __init__(self, message, status_code=None):
        super().__init__(message)
        if status_code:
            self.status_code = status_code


def exception_handler(exc, context):
    # Imported here to avoid a circular import (DRF views load the authentication settings).
    from rest_framework.views import exception_handler as drf_exception_handler

    response = drf_exception_handler(exc, context)
    if response is None:
        # Unexpected error: log the type only, never request data.
        logger.exception("Unhandled error in %s", context.get("view").__class__.__name__)
        return Response({"error": "Internal server error."}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

    if isinstance(exc, ValidationError):
        response.data = {"error": "Validation failed.", "details": response.data}
    else:
        detail = response.data.get("detail", exc) if isinstance(response.data, dict) else exc
        response.data = {"error": str(detail)}
    return response
