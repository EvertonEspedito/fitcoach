from django.http import JsonResponse
from drf_spectacular.utils import extend_schema, inline_serializer
from rest_framework import serializers
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from .exceptions import error_body


class HealthView(APIView):
    """Verificação simples de disponibilidade."""

    authentication_classes: list = []
    permission_classes = [AllowAny]

    @extend_schema(
        responses=inline_serializer("Health", {"status": serializers.CharField()}),
    )
    def get(self, request):
        return Response({"status": "ok"})


def not_found(request, exception=None):
    return JsonResponse(error_body("not_found", "Recurso não encontrado."), status=404)


def server_error(request):
    return JsonResponse(
        error_body("server_error", "Erro interno. Tente novamente em instantes."), status=500
    )
