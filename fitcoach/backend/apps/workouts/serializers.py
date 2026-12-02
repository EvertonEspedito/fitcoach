from decimal import Decimal

from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import extend_schema_field
from rest_framework import serializers

from apps.progress.metrics import session_summary
from apps.progress.selectors import to_session_data

from .models import (
    PlannedSet,
    SessionExercise,
    SetLog,
    TrainingPlan,
    Workout,
    WorkoutExercise,
    WorkoutSession,
)


def load_field() -> serializers.DecimalField:
    return serializers.DecimalField(
        max_digits=6,
        decimal_places=2,
        min_value=Decimal("0"),
        max_value=Decimal("1000"),
        required=False,
        allow_null=True,
    )


def optional_int(minimum: int, maximum: int) -> serializers.IntegerField:
    return serializers.IntegerField(
        min_value=minimum, max_value=maximum, required=False, allow_null=True
    )


def _ensure_unique_ids(items: list) -> None:
    """IDs repetidos dentro do mesmo envio são erro do cliente."""
    for group in (items, [s for item in items for s in item["sets"]]):
        ids = [entry["id"] for entry in group if entry.get("id")]
        if len(ids) != len(set(ids)):
            raise serializers.ValidationError("Há identificadores repetidos.")


# --- Entrada: treinos e planos ------------------------------------------------


class PlannedSetInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    reps_min = optional_int(1, 1000)
    reps_max = optional_int(1, 1000)
    load_kg = load_field()
    duration_seconds = optional_int(1, 86400)

    def validate(self, attrs):
        minimum, maximum = attrs.get("reps_min"), attrs.get("reps_max")
        duration = attrs.get("duration_seconds")
        has_reps = minimum is not None or maximum is not None
        if has_reps == (duration is not None):
            raise serializers.ValidationError("Informe repetições ou duração, não ambas.")
        if has_reps:
            attrs["reps_min"] = minimum if minimum is not None else maximum
            attrs["reps_max"] = maximum if maximum is not None else minimum
            if attrs["reps_min"] > attrs["reps_max"]:
                raise serializers.ValidationError(
                    "O mínimo de repetições não pode superar o máximo."
                )
        return attrs


class WorkoutExerciseInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    exercise_id = serializers.UUIDField()
    rest_seconds = serializers.IntegerField(min_value=0, max_value=3600, required=False)
    notes = serializers.CharField(max_length=500, allow_blank=True, required=False)
    sets = PlannedSetInputSerializer(many=True, allow_empty=False, max_length=20)


class WorkoutInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    name = serializers.CharField(max_length=80)
    notes = serializers.CharField(max_length=2000, allow_blank=True, required=False)
    plan_id = serializers.UUIDField(required=False, allow_null=True)
    weekdays = serializers.ListField(
        child=serializers.IntegerField(min_value=0, max_value=6), max_length=7, required=False
    )
    order = serializers.IntegerField(min_value=0, max_value=1000, required=False)
    exercises = WorkoutExerciseInputSerializer(many=True, required=False, max_length=40)

    def validate_weekdays(self, value):
        return sorted(set(value))

    def validate_exercises(self, value):
        _ensure_unique_ids(value)
        return value


class WorkoutUpdateSerializer(WorkoutInputSerializer):
    id = None
    version = serializers.IntegerField(min_value=1)
    name = serializers.CharField(max_length=80, required=False)


class PlanInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    name = serializers.CharField(max_length=80)
    description = serializers.CharField(max_length=2000, allow_blank=True, required=False)
    is_active = serializers.BooleanField(required=False)


class PlanUpdateSerializer(PlanInputSerializer):
    id = None
    version = serializers.IntegerField(min_value=1)
    name = serializers.CharField(max_length=80, required=False)


# --- Entrada: sessões -----------------------------------------------------------


class SetLogInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    reps = optional_int(0, 1000)
    load_kg = load_field()
    duration_seconds = optional_int(0, 86400)
    is_completed = serializers.BooleanField(required=False)
    completed_at = serializers.DateTimeField(required=False, allow_null=True)

    def validate(self, attrs):
        if attrs.get("is_completed"):
            if attrs.get("reps") is None and attrs.get("duration_seconds") is None:
                raise serializers.ValidationError(
                    "Uma série concluída precisa de repetições ou duração."
                )
        return attrs


class SessionExerciseInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    exercise_id = serializers.UUIDField()
    rest_seconds = serializers.IntegerField(min_value=0, max_value=3600, required=False)
    sets = SetLogInputSerializer(many=True, max_length=50)


class SessionInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    workout_id = serializers.UUIDField(required=False, allow_null=True)
    workout_name = serializers.CharField(max_length=80, required=False)
    status = serializers.ChoiceField(choices=WorkoutSession.Status.choices, required=False)
    started_at = serializers.DateTimeField(required=False)
    ended_at = serializers.DateTimeField(required=False, allow_null=True)
    active_seconds = serializers.IntegerField(min_value=0, max_value=86400, required=False)
    local_date = serializers.DateField(required=False)
    notes = serializers.CharField(max_length=2000, allow_blank=True, required=False)
    exercises = SessionExerciseInputSerializer(many=True, required=False, max_length=60)

    def validate_exercises(self, value):
        _ensure_unique_ids(value)
        return value


class SessionUpdateSerializer(SessionInputSerializer):
    id = None
    workout_id = None
    workout_name = None
    started_at = None
    local_date = None
    version = serializers.IntegerField(min_value=1)


# --- Parâmetros de consulta ---------------------------------------------------


class WorkoutFilterSerializer(serializers.Serializer):
    plan_id = serializers.UUIDField(required=False)


class SessionFilterSerializer(serializers.Serializer):
    status = serializers.ChoiceField(choices=WorkoutSession.Status.choices, required=False)

    def get_fields(self):
        fields = super().get_fields()
        # "from" é palavra reservada do Python, por isso é declarado aqui.
        fields["from"] = serializers.DateField(required=False)
        fields["to"] = serializers.DateField(required=False)
        return fields


class VersionQuerySerializer(serializers.Serializer):
    version = serializers.IntegerField(min_value=1, required=False)


class PlanDeleteQuerySerializer(VersionQuerySerializer):
    delete_workouts = serializers.BooleanField(required=False)


# --- Saída ------------------------------------------------------------------------


class PlannedSetSerializer(serializers.ModelSerializer):
    class Meta:
        model = PlannedSet
        fields = ["id", "order", "reps_min", "reps_max", "load_kg", "duration_seconds"]


class WorkoutExerciseSerializer(serializers.ModelSerializer):
    exercise_id = serializers.UUIDField(read_only=True)
    exercise_name = serializers.CharField(source="exercise.name", read_only=True)
    primary_group = serializers.CharField(source="exercise.primary_group_id", read_only=True)
    measure_type = serializers.CharField(source="exercise.measure_type", read_only=True)
    sets = PlannedSetSerializer(many=True, read_only=True)

    class Meta:
        model = WorkoutExercise
        fields = [
            "id",
            "exercise_id",
            "exercise_name",
            "primary_group",
            "measure_type",
            "order",
            "rest_seconds",
            "notes",
            "sets",
        ]


class WorkoutSerializer(serializers.ModelSerializer):
    plan_id = serializers.UUIDField(read_only=True, allow_null=True)
    weekdays = serializers.ListField(child=serializers.IntegerField(), read_only=True)
    exercises = WorkoutExerciseSerializer(many=True, read_only=True)

    class Meta:
        model = Workout
        fields = [
            "id",
            "name",
            "notes",
            "plan_id",
            "weekdays",
            "order",
            "exercises",
            "version",
            "created_at",
            "updated_at",
        ]


class PlanSerializer(serializers.ModelSerializer):
    workout_ids = serializers.SerializerMethodField()

    class Meta:
        model = TrainingPlan
        fields = [
            "id",
            "name",
            "description",
            "source",
            "is_active",
            "workout_ids",
            "version",
            "created_at",
            "updated_at",
        ]

    @extend_schema_field(serializers.ListField(child=serializers.UUIDField()))
    def get_workout_ids(self, plan):
        return [str(workout.id) for workout in plan.alive_workouts]


class SetLogSerializer(serializers.ModelSerializer):
    class Meta:
        model = SetLog
        fields = [
            "id",
            "order",
            "reps",
            "load_kg",
            "duration_seconds",
            "is_completed",
            "completed_at",
        ]


class SessionExerciseSerializer(serializers.ModelSerializer):
    exercise_id = serializers.UUIDField(read_only=True)
    sets = SetLogSerializer(many=True, read_only=True)

    class Meta:
        model = SessionExercise
        fields = ["id", "exercise_id", "exercise_name", "order", "rest_seconds", "sets"]


class SessionSerializer(serializers.ModelSerializer):
    workout_id = serializers.UUIDField(read_only=True, allow_null=True)
    exercises = SessionExerciseSerializer(many=True, read_only=True)
    summary = serializers.SerializerMethodField()

    class Meta:
        model = WorkoutSession
        fields = [
            "id",
            "workout_id",
            "workout_name",
            "status",
            "started_at",
            "ended_at",
            "active_seconds",
            "local_date",
            "notes",
            "exercises",
            "summary",
            "version",
            "created_at",
            "updated_at",
        ]

    @extend_schema_field(OpenApiTypes.OBJECT)
    def get_summary(self, session):
        return session_summary(to_session_data(session))
