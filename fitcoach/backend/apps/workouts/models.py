"""Treino planejado (plano > treino > exercício > série) e treino executado."""

import uuid

from django.conf import settings
from django.db import models

from apps.core.models import SyncModel


class TrainingPlan(SyncModel):
    class Source(models.TextChoices):
        MANUAL = "manual", "Manual"
        AI = "ai", "Inteligência Artificial"

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="plans"
    )
    name = models.CharField(max_length=80)
    description = models.TextField(blank=True)
    source = models.CharField(max_length=10, choices=Source.choices, default=Source.MANUAL)
    is_active = models.BooleanField(default=False)

    class Meta:
        ordering = ["-created_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["user"],
                condition=models.Q(is_active=True, deleted_at__isnull=True),
                name="one_active_plan_per_user",
            )
        ]


class Workout(SyncModel):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="workouts"
    )
    plan = models.ForeignKey(
        TrainingPlan,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="workouts",
    )
    name = models.CharField(max_length=80)
    notes = models.TextField(blank=True)
    # 0 = segunda-feira ... 6 = domingo.
    weekdays = models.JSONField(default=list, blank=True)
    order = models.PositiveSmallIntegerField(default=0)

    class Meta:
        ordering = ["order", "created_at"]
        indexes = [models.Index(fields=["user", "deleted_at"])]


class WorkoutExercise(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    workout = models.ForeignKey(Workout, on_delete=models.CASCADE, related_name="exercises")
    exercise = models.ForeignKey(
        "exercises.Exercise", on_delete=models.PROTECT, related_name="workout_items"
    )
    order = models.PositiveSmallIntegerField()
    rest_seconds = models.PositiveSmallIntegerField(default=60)
    notes = models.CharField(max_length=500, blank=True)

    class Meta:
        ordering = ["order"]
        constraints = [
            models.UniqueConstraint(fields=["workout", "order"], name="workout_exercise_order")
        ]


class PlannedSet(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    workout_exercise = models.ForeignKey(
        WorkoutExercise, on_delete=models.CASCADE, related_name="sets"
    )
    order = models.PositiveSmallIntegerField()
    reps_min = models.PositiveSmallIntegerField(null=True, blank=True)
    reps_max = models.PositiveSmallIntegerField(null=True, blank=True)
    load_kg = models.DecimalField(max_digits=6, decimal_places=2, null=True, blank=True)
    duration_seconds = models.PositiveIntegerField(null=True, blank=True)

    class Meta:
        ordering = ["order"]
        constraints = [
            models.UniqueConstraint(fields=["workout_exercise", "order"], name="planned_set_order")
        ]


class WorkoutSession(SyncModel):
    class Status(models.TextChoices):
        IN_PROGRESS = "in_progress", "Em andamento"
        PAUSED = "paused", "Pausada"
        COMPLETED = "completed", "Concluída"
        DISCARDED = "discarded", "Descartada"

    FINAL_STATUSES = (Status.COMPLETED, Status.DISCARDED)

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="sessions"
    )
    workout = models.ForeignKey(
        Workout, null=True, blank=True, on_delete=models.SET_NULL, related_name="sessions"
    )
    # Cópia do nome: o histórico não muda quando o treino é editado.
    workout_name = models.CharField(max_length=80)
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.IN_PROGRESS)
    started_at = models.DateTimeField()
    ended_at = models.DateTimeField(null=True, blank=True)
    active_seconds = models.PositiveIntegerField(default=0)
    # Data no calendário do usuário, informada pelo aplicativo.
    local_date = models.DateField()
    notes = models.TextField(blank=True)

    class Meta:
        ordering = ["-started_at"]
        indexes = [models.Index(fields=["user", "local_date"])]


class SessionExercise(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    session = models.ForeignKey(WorkoutSession, on_delete=models.CASCADE, related_name="exercises")
    exercise = models.ForeignKey(
        "exercises.Exercise", on_delete=models.PROTECT, related_name="session_items"
    )
    exercise_name = models.CharField(max_length=100)
    order = models.PositiveSmallIntegerField()
    rest_seconds = models.PositiveSmallIntegerField(default=60)

    class Meta:
        ordering = ["order"]
        constraints = [
            models.UniqueConstraint(fields=["session", "order"], name="session_exercise_order")
        ]


class SetLog(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    session_exercise = models.ForeignKey(
        SessionExercise, on_delete=models.CASCADE, related_name="sets"
    )
    order = models.PositiveSmallIntegerField()
    reps = models.PositiveSmallIntegerField(null=True, blank=True)
    load_kg = models.DecimalField(max_digits=6, decimal_places=2, null=True, blank=True)
    duration_seconds = models.PositiveIntegerField(null=True, blank=True)
    is_completed = models.BooleanField(default=False)
    completed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["order"]
        constraints = [
            models.UniqueConstraint(fields=["session_exercise", "order"], name="set_log_order")
        ]
