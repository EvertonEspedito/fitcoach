from django.db.models import Prefetch
from django.shortcuts import get_object_or_404

from .models import SessionExercise, TrainingPlan, Workout, WorkoutExercise, WorkoutSession


def workouts_for(user):
    entries = WorkoutExercise.objects.select_related("exercise").prefetch_related("sets")
    return (
        Workout.objects.alive()
        .filter(user=user)
        .prefetch_related(Prefetch("exercises", queryset=entries))
        .order_by("order", "created_at", "id")
    )


def get_workout(user, pk) -> Workout:
    return get_object_or_404(workouts_for(user), pk=pk)


def plans_for(user):
    return (
        TrainingPlan.objects.alive()
        .filter(user=user)
        .prefetch_related(
            Prefetch("workouts", queryset=Workout.objects.alive(), to_attr="alive_workouts")
        )
        .order_by("-is_active", "-created_at", "id")
    )


def get_plan(user, pk) -> TrainingPlan:
    return get_object_or_404(plans_for(user), pk=pk)


def sessions_for(user):
    entries = SessionExercise.objects.prefetch_related("sets")
    return (
        WorkoutSession.objects.alive()
        .filter(user=user)
        .prefetch_related(Prefetch("exercises", queryset=entries))
        .order_by("-started_at", "id")
    )


def get_session(user, pk) -> WorkoutSession:
    return get_object_or_404(sessions_for(user), pk=pk)
