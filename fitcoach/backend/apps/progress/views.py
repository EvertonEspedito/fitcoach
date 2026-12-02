from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import extend_schema
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core.dates import local_today
from apps.core.validation import validated_body, validated_query

from . import selectors, services
from .serializers import (
    DashboardQuerySerializer,
    HistoryQuerySerializer,
    MeasurementInputSerializer,
    MeasurementSerializer,
    MeasurementUpdateSerializer,
    MeasurementVersionSerializer,
)


class ProgressView(APIView):
    @extend_schema(
        parameters=[DashboardQuerySerializer],
        responses=OpenApiTypes.OBJECT,
        description="Dados do painel inicial.",
    )
    def get(self, request):
        query = validated_query(DashboardQuerySerializer, request)
        today = query.get("today") or local_today()
        if not 2000 <= today.year <= 2100:
            today = local_today()
        return Response(selectors.dashboard(request.user, today))

    @extend_schema(request=MeasurementInputSerializer, responses={201: MeasurementSerializer})
    def post(self, request):
        data = validated_body(MeasurementInputSerializer, request)
        measurement = services.create_measurement(request.user, data)
        return Response(MeasurementSerializer(measurement).data, status=status.HTTP_201_CREATED)


class HistoryView(APIView):
    @extend_schema(
        parameters=[HistoryQuerySerializer],
        responses=OpenApiTypes.OBJECT,
        description="Histórico por período, com comparação opcional.",
    )
    def get(self, request):
        query = validated_query(HistoryQuerySerializer, request)
        return Response(
            selectors.history(
                request.user,
                query["from"],
                query["to"],
                exercise_id=query.get("exercise_id"),
                compare=query.get("compare", False),
            )
        )


class MeasurementDetailView(APIView):
    @extend_schema(request=MeasurementUpdateSerializer, responses=MeasurementSerializer)
    def patch(self, request, pk):
        data = validated_body(MeasurementUpdateSerializer, request)
        measurement = services.update_measurement(request.user, pk, data)
        return Response(MeasurementSerializer(measurement).data)

    @extend_schema(parameters=[MeasurementVersionSerializer], responses={204: None})
    def delete(self, request, pk):
        query = validated_query(MeasurementVersionSerializer, request)
        services.delete_measurement(request.user, pk, query.get("version"))
        return Response(status=status.HTTP_204_NO_CONTENT)
