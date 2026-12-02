"""Escrita de planos, treinos e sessões.

Exercícios e séries são substituídos em bloco: a ordem é a posição na lista.
"""

from datetime import timedelta

from django.contrib.auth import get_user_model
from django.db import IntegrityError, transaction
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from apps.core.dates import local_today, to_local_date
from apps.core.exceptions import AppError
from apps.core.services import check_version, get_owned, id_conflict
from apps.exercises.models import Exercise

from . import selectors
from .models import (
    PlannedSet,
    SessionExercise,
    SetLog,
    TrainingPlan,
    Workout,
    WorkoutExercise,
    WorkoutSession,
)

FREE_WORKOUT_NAME = "Treino livre"


def _with_id(item: dict) -> dict:
    """Usa o UUID enviado pelo app; sem ele, o modelo gera um novo."""
    return {"id": item["id"]} if item.get("id") else {}


def _load_exercises(items: list, already_used: set) -> dict:
    """Confere os exercícios. Desativados só passam se já estavam em uso."""
    ids = {item["exercise_id"] for item in items}
    found = {exercise.id: exercise for exercise in Exercise.objects.filter(pk__in=ids)}
    unavailable = [
        str(pk)
        for pk in ids
        if pk not in found or (not found[pk].is_active and pk not in already_used)
    ]
    if unavailable:
        raise ValidationError(
            {"exercises": f"Exercício inexistente ou indisponível: {', '.join(unavailable)}"}
        )
    return found


# --- Treinos ----------------------------------------------------------------


def _resolve_plan(user, plan_id):
    if plan_id is None:
        return None
    plan = TrainingPlan.objects.alive().filter(user=user, pk=plan_id).first()
    if plan is None:
        raise ValidationError({"plan_id": "Plano não encontrado."})
    return plan


def _replace_workout_exercises(workout: Workout, items: list, found: dict) -> None:
    workout.exercises.all().delete()
    for order, item in enumerate(items):
        exercise = found[item["exercise_id"]]
        entry = WorkoutExercise.objects.create(
            **_with_id(item),
            workout=workout,
            exercise=exercise,
            order=order,
            rest_seconds=item.get("rest_seconds", exercise.rest_seconds),
            notes=item.get("notes", ""),
        )
        PlannedSet.objects.bulk_create(
            [
                PlannedSet(
                    **_with_id(planned),
                    workout_exercise=entry,
                    order=position,
                    reps_min=planned.get("reps_min"),
                    reps_max=planned.get("reps_max"),
                    load_kg=planned.get("load_kg"),
                    duration_seconds=planned.get("duration_seconds"),
                )
                for position, planned in enumerate(item["sets"])
            ]
        )


def create_workout(user, data: dict) -> Workout:
    data = dict(data)
    items = data.pop("exercises", [])
    plan = _resolve_plan(user, data.pop("plan_id", None))
    found = _load_exercises(items, set())
    try:
        with transaction.atomic():
            workout = Workout.objects.create(user=user, plan=plan, **data)
            _replace_workout_exercises(workout, items, found)
    except IntegrityError as exc:
        raise id_conflict() from exc
    return selectors.get_workout(user, workout.pk)


def update_workout(user, pk, data: dict) -> Workout:
    data = dict(data)
    version = data.pop("version")
    items = data.pop("exercises", None)
    try:
        with transaction.atomic():
            workout = get_owned(Workout, user, pk, lock=True)
            check_version(workout, version)
            if "plan_id" in data:
                workout.plan = _resolve_plan(user, data.pop("plan_id"))
            for field, value in data.items():
                setattr(workout, field, value)
            if items is not None:
                used = set(workout.exercises.values_list("exercise_id", flat=True))
                _replace_workout_exercises(workout, items, _load_exercises(items, used))
            workout.bump_and_save()
    except IntegrityError as exc:
        raise id_conflict() from exc
    return selectors.get_workout(user, pk)


def delete_workout(user, pk, version=None) -> None:
    with transaction.atomic():
        workout = get_owned(Workout, user, pk, lock=True)
        check_version(workout, version)
        workout.soft_delete()


# --- Planos -----------------------------------------------------------------


def _lock_user(user) -> None:
    """Serializa mudanças de plano ativo do mesmo usuário."""
    get_user_model().objects.select_for_update().get(pk=user.pk)


def _deactivate_other_plans(user, keep_pk=None) -> None:
    others = TrainingPlan.objects.alive().filter(user=user, is_active=True)
    if keep_pk is not None:
        others = others.exclude(pk=keep_pk)
    for plan in others.select_for_update():
        plan.is_active = False
        plan.bump_and_save()


def create_plan(user, data: dict) -> TrainingPlan:
    try:
        with transaction.atomic():
            _lock_user(user)
            if data.get("is_active"):
                _deactivate_other_plans(user)
            plan = TrainingPlan.objects.create(user=user, **data)
    except IntegrityError as exc:
        raise id_conflict() from exc
    return selectors.get_plan(user, plan.pk)


def update_plan(user, pk, data: dict) -> TrainingPlan:
    data = dict(data)
    version = data.pop("version")
    with transaction.atomic():
        _lock_user(user)
        plan = get_owned(TrainingPlan, user, pk, lock=True)
        check_version(plan, version)
        if data.get("is_active"):
            _deactivate_other_plans(user, keep_pk=plan.pk)
        for field, value in data.items():
            setattr(plan, field, value)
        plan.bump_and_save()
    return selectors.get_plan(user, pk)


def delete_plan(user, pk, version=None, delete_workouts: bool = False) -> None:
    """Por padrão os treinos são mantidos, apenas desvinculados do plano."""
    with transaction.atomic():
        _lock_user(user)
        plan = get_owned(TrainingPlan, user, pk, lock=True)
        check_version(plan, version)
        for workout in Workout.objects.alive().filter(plan=plan).select_for_update():
            if delete_workouts:
                workout.soft_delete()
            else:
                workout.plan = None
                workout.bump_and_save()
        plan.is_active = False
        plan.soft_delete()


# --- Sessões ------------------------------------------------------------------


def _items_from_workout(workout: Workout) -> list:
    """Preenche a sessão com o que foi planejado, ainda sem séries concluídas."""
    return [
        {
            "exercise_id": entry.exercise_id,
            "rest_seconds": entry.rest_seconds,
            "sets": [
                {
                    "reps": planned.reps_min,
                    "load_kg": planned.load_kg,
                    "duration_seconds": planned.duration_seconds,
                    "is_completed": False,
                }
                for planned in entry.sets.all()
            ],
        }
        for entry in workout.exercises.all()
    ]


def _replace_session_exercises(session: WorkoutSession, items: list, found: dict) -> None:
    previous = list(session.exercises.prefetch_related("sets"))
    names = {entry.exercise_id: entry.exercise_name for entry in previous}
    completed_times = {
        logged.id: logged.completed_at for entry in previous for logged in entry.sets.all()
    }
    session.exercises.all().delete()
    now = timezone.now()

    for order, item in enumerate(items):
        exercise = found[item["exercise_id"]]
        entry = SessionExercise.objects.create(
            **_with_id(item),
            session=session,
            exercise=exercise,
            exercise_name=names.get(exercise.id, exercise.name),
            order=order,
            rest_seconds=item.get("rest_seconds", exercise.rest_seconds),
        )
        logs = []
        for position, logged in enumerate(item["sets"]):
            done = logged.get("is_completed", False)
            completed_at = None
            if done:
                completed_at = (
                    logged.get("completed_at") or completed_times.get(logged.get("id")) or now
                )
            logs.append(
                SetLog(
                    **_with_id(logged),
                    session_exercise=entry,
                    order=position,
                    reps=logged.get("reps"),
                    load_kg=logged.get("load_kg"),
                    duration_seconds=logged.get("duration_seconds"),
                    is_completed=done,
                    completed_at=completed_at,
                )
            )
        SetLog.objects.bulk_create(logs)


def _check_session_times(started_at, ended_at) -> None:
    if ended_at is not None and ended_at < started_at:
        raise ValidationError({"ended_at": "O término não pode ser anterior ao início."})


def create_session(user, data: dict) -> WorkoutSession:
    data = dict(data)
    items = data.pop("exercises", None)
    workout_id = data.pop("workout_id", None)
    workout = None
    if workout_id is not None:
        workout = selectors.workouts_for(user).filter(pk=workout_id).first()
        if workout is None:
            raise ValidationError({"workout_id": "Treino não encontrado."})
    if items is None:
        items = _items_from_workout(workout) if workout else []

    name = data.pop("workout_name", "") or (workout.name if workout else FREE_WORKOUT_NAME)
    started_at = data.pop("started_at", None) or timezone.now()
    local_date = data.pop("local_date", None) or to_local_date(started_at)
    if local_date > local_today() + timedelta(days=1):
        raise ValidationError({"local_date": "A data não pode estar no futuro."})
    if data.get("status") == WorkoutSession.Status.COMPLETED and not data.get("ended_at"):
        data["ended_at"] = timezone.now()
    _check_session_times(started_at, data.get("ended_at"))

    used = {entry.exercise_id for entry in workout.exercises.all()} if workout else set()
    found = _load_exercises(items, used)
    try:
        with transaction.atomic():
            session = WorkoutSession.objects.create(
                user=user,
                workout=workout,
                workout_name=name,
                started_at=started_at,
                local_date=local_date,
                **data,
            )
            _replace_session_exercises(session, items, found)
    except IntegrityError as exc:
        raise id_conflict() from exc
    return selectors.get_session(user, session.pk)


def update_session(user, pk, data: dict) -> WorkoutSession:
    data = dict(data)
    version = data.pop("version")
    items = data.pop("exercises", None)
    try:
        with transaction.atomic():
            session = get_owned(WorkoutSession, user, pk, lock=True)
            check_version(session, version)
            status = data.get("status", session.status)
            if session.status in WorkoutSession.FINAL_STATUSES and status != session.status:
                raise AppError(
                    "Uma sessão encerrada não pode mudar de estado.",
                    code="invalid_status_transition",
                )
            if status == WorkoutSession.Status.COMPLETED:
                if not data.get("ended_at", session.ended_at):
                    data["ended_at"] = timezone.now()
            _check_session_times(session.started_at, data.get("ended_at", session.ended_at))
            for field, value in data.items():
                setattr(session, field, value)
            if items is not None:
                used = set(session.exercises.values_list("exercise_id", flat=True))
                _replace_session_exercises(session, items, _load_exercises(items, used))
            session.bump_and_save()
    except IntegrityError as exc:
        raise id_conflict() from exc
    return selectors.get_session(user, pk)


def delete_session(user, pk, version=None) -> None:
    with transaction.atomic():
        session = get_owned(WorkoutSession, user, pk, lock=True)
        check_version(session, version)
        session.soft_delete()
