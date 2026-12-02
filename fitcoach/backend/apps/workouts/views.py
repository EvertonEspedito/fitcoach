from drf_spectacular.utils import extend_schema
from rest_framework import generics, status
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core.validation import validated_body, validated_query

from . import selectors, services
from .serializers import (
    PlanDeleteQuerySerializer,
    PlanInputSerializer,
    PlanSerializer,
    PlanUpdateSerializer,
    SessionFilterSerializer,
    SessionInputSerializer,
    SessionSerializer,
    SessionUpdateSerializer,
    VersionQuerySerializer,
    WorkoutFilterSerializer,
    WorkoutInputSerializer,
    WorkoutSerializer,
    WorkoutUpdateSerializer,
)


class _PaginatedView(generics.GenericAPIView):
    def paginated(self, queryset):
        page = self.paginate_queryset(queryset)
        return self.get_paginated_response(self.get_serializer(page, many=True).data)


class WorkoutListView(_PaginatedView):
    serializer_class = WorkoutSerializer

    @extend_schema(parameters=[WorkoutFilterSerializer], responses=WorkoutSerializer(many=True))
    def get(self, request):
        filters = validated_query(WorkoutFilterSerializer, request)
        queryset = selectors.workouts_for(request.user)
        if "plan_id" in filters:
            queryset = queryset.filter(plan_id=filters["plan_id"])
        return self.paginated(queryset)

    @extend_schema(request=WorkoutInputSerializer, responses={201: WorkoutSerializer})
    def post(self, request):
        data = validated_body(WorkoutInputSerializer, request)
        workout = services.create_workout(request.user, data)
        return Response(WorkoutSerializer(workout).data, status=status.HTTP_201_CREATED)


class WorkoutDetailView(APIView):
    @extend_schema(responses=WorkoutSerializer)
    def get(self, request, pk):
        return Response(WorkoutSerializer(selectors.get_workout(request.user, pk)).data)

    @extend_schema(request=WorkoutUpdateSerializer, responses=WorkoutSerializer)
    def patch(self, request, pk):
        data = validated_body(WorkoutUpdateSerializer, request)
        workout = services.update_workout(request.user, pk, data)
        return Response(WorkoutSerializer(workout).data)

    @extend_schema(parameters=[VersionQuerySerializer], responses={204: None})
    def delete(self, request, pk):
        query = validated_query(VersionQuerySerializer, request)
        services.delete_workout(request.user, pk, query.get("version"))
        return Response(status=status.HTTP_204_NO_CONTENT)


class PlanListView(_PaginatedView):
    serializer_class = PlanSerializer

    @extend_schema(responses=PlanSerializer(many=True))
    def get(self, request):
        return self.paginated(selectors.plans_for(request.user))

    @extend_schema(request=PlanInputSerializer, responses={201: PlanSerializer})
    def post(self, request):
        data = validated_body(PlanInputSerializer, request)
        plan = services.create_plan(request.user, data)
        return Response(PlanSerializer(plan).data, status=status.HTTP_201_CREATED)


class PlanDetailView(APIView):
    @extend_schema(responses=PlanSerializer)
    def get(self, request, pk):
        return Response(PlanSerializer(selectors.get_plan(request.user, pk)).data)

    @extend_schema(request=PlanUpdateSerializer, responses=PlanSerializer)
    def patch(self, request, pk):
        data = validated_body(PlanUpdateSerializer, request)
        return Response(PlanSerializer(services.update_plan(request.user, pk, data)).data)

    @extend_schema(parameters=[PlanDeleteQuerySerializer], responses={204: None})
    def delete(self, request, pk):
        query = validated_query(PlanDeleteQuerySerializer, request)
        services.delete_plan(
            request.user,
            pk,
            version=query.get("version"),
            delete_workouts=query.get("delete_workouts", False),
        )
        return Response(status=status.HTTP_204_NO_CONTENT)


class SessionListView(_PaginatedView):
    serializer_class = SessionSerializer

    @extend_schema(parameters=[SessionFilterSerializer], responses=SessionSerializer(many=True))
    def get(self, request):
        filters = validated_query(SessionFilterSerializer, request)
        queryset = selectors.sessions_for(request.user)
        if "status" in filters:
            queryset = queryset.filter(status=filters["status"])
        if "from" in filters:
            queryset = queryset.filter(local_date__gte=filters["from"])
        if "to" in filters:
            queryset = queryset.filter(local_date__lte=filters["to"])
        return self.paginated(queryset)

    @extend_schema(request=SessionInputSerializer, responses={201: SessionSerializer})
    def post(self, request):
        data = validated_body(SessionInputSerializer, request)
        session = services.create_session(request.user, data)
        return Response(SessionSerializer(session).data, status=status.HTTP_201_CREATED)


class SessionDetailView(APIView):
    @extend_schema(responses=SessionSerializer)
    def get(self, request, pk):
        return Response(SessionSerializer(selectors.get_session(request.user, pk)).data)

    @extend_schema(request=SessionUpdateSerializer, responses=SessionSerializer)
    def patch(self, request, pk):
        data = validated_body(SessionUpdateSerializer, request)
        session = services.update_session(request.user, pk, data)
        return Response(SessionSerializer(session).data)

    @extend_schema(parameters=[VersionQuerySerializer], responses={204: None})
    def delete(self, request, pk):
        query = validated_query(VersionQuerySerializer, request)
        services.delete_session(request.user, pk, query.get("version"))
        return Response(status=status.HTTP_204_NO_CONTENT)
