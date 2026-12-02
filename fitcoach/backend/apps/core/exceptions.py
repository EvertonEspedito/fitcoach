"""Formato único de erro: {"error": {"code", "message", "details"}}."""

import logging

from django.conf import settings
from django.core.exceptions import PermissionDenied as DjangoPermissionDenied
from django.core.exceptions import ValidationError as DjangoValidationError
from django.http import Http404
from rest_framework import exceptions, status
from rest_framework.response import Response
from rest_framework.serializers import as_serializer_error
from rest_framework.views import exception_handler as drf_exception_handler

logger = logging.getLogger(__name__)


class AppError(exceptions.APIException):
    """Erro de regra de negócio com código estável para o aplicativo."""

    status_code = status.HTTP_400_BAD_REQUEST
    default_detail = "Não foi possível concluir a operação."
    default_code = "bad_request"

    def __init__(self, message=None, code=None, details=None):
        self.error_code = code or self.default_code
        self.message = message or self.default_detail
        self.details = details
        super().__init__(detail=self.message, code=self.error_code)


class ConflictError(AppError):
    status_code = status.HTTP_409_CONFLICT
    default_detail = "O registro foi alterado em outro lugar."
    default_code = "conflict"


def error_body(code, message, details=None) -> dict:
    return {"error": {"code": code, "message": message, "details": details}}


def exception_handler(exc, context):
    if isinstance(exc, DjangoValidationError):
        exc = exceptions.ValidationError(as_serializer_error(exc))
    elif isinstance(exc, Http404):
        exc = exceptions.NotFound("Registro não encontrado.")
    elif isinstance(exc, DjangoPermissionDenied):
        exc = exceptions.PermissionDenied()

    response = drf_exception_handler(exc, context)

    if response is None:
        if settings.DEBUG:
            return None
        request = context.get("request")
        logger.exception("Erro não tratado em %s", getattr(request, "path", "?"))
        return Response(
            error_body("server_error", "Erro interno. Tente novamente em instantes."),
            status=status.HTTP_500_INTERNAL_SERVER_ERROR,
        )

    if isinstance(exc, AppError):
        response.data = error_body(exc.error_code, str(exc.message), exc.details)
    elif isinstance(exc, exceptions.ValidationError):
        response.data = error_body("validation_error", "Dados inválidos.", response.data)
    else:
        data = response.data if isinstance(response.data, dict) else {}
        code = data.get("code") or getattr(exc, "default_code", "error")
        message = data.get("detail") or "Não foi possível concluir a operação."
        details = None
        if isinstance(exc, exceptions.Throttled) and exc.wait is not None:
            details = {"retry_after_seconds": int(exc.wait)}
        response.data = error_body(str(code), str(message), details)
    return response
