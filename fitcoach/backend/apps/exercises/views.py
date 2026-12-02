from drf_spectacular.utils import extend_schema
from rest_framework import generics

from . import selectors
from .models import Equipment, Exercise
from .serializers import (
    CategorySerializer,
    EquipmentSerializer,
    ExerciseFilterSerializer,
    ExerciseSerializer,
)


@extend_schema(parameters=[ExerciseFilterSerializer])
class ExerciseListView(generics.ListAPIView):
    serializer_class = ExerciseSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return Exercise.objects.none()
        filters = ExerciseFilterSerializer(data=self.request.query_params)
        filters.is_valid(raise_exception=True)
        return selectors.search_exercises(filters.validated_data)


class ExerciseDetailView(generics.RetrieveAPIView):
    """Inclui exercícios desativados, que podem constar no histórico."""

    serializer_class = ExerciseSerializer

    def get_queryset(self):
        return selectors.exercise_queryset()


class CategoryListView(generics.ListAPIView):
    serializer_class = CategorySerializer
    pagination_class = None

    def get_queryset(self):
        return selectors.categories()


class EquipmentListView(generics.ListAPIView):
    serializer_class = EquipmentSerializer
    pagination_class = None
    queryset = Equipment.objects.all()
