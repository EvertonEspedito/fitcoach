from django.db.models import Count, Q

from .catalog import normalize_text
from .models import Exercise, MuscleGroup


def exercise_queryset():
    return Exercise.objects.select_related("primary_group").prefetch_related(
        "secondary_groups", "equipment"
    )


def search_exercises(filters: dict):
    queryset = exercise_queryset().filter(is_active=True)

    for term in normalize_text(filters.get("search", "")).split():
        queryset = queryset.filter(search_text__contains=term)

    group = filters.get("group")
    if group:
        condition = Q(primary_group_id=group)
        if filters.get("include_secondary"):
            condition |= Q(secondary_groups__slug=group)
        queryset = queryset.filter(condition)
    if filters.get("equipment"):
        queryset = queryset.filter(equipment__slug=filters["equipment"])
    if filters.get("difficulty"):
        queryset = queryset.filter(difficulty=filters["difficulty"])
    return queryset.distinct().order_by("name", "id")


def categories():
    return MuscleGroup.objects.annotate(
        exercise_count=Count("primary_exercises", filter=Q(primary_exercises__is_active=True))
    ).order_by("order", "name")
