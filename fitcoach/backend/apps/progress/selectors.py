"""Consultas que montam o painel e o histórico."""

from datetime import date, timedelta

from django.db.models import Q

from apps.workouts.models import WorkoutSession
from apps.workouts.selectors import sessions_for, workouts_for

from . import metrics
from .models import BodyMeasurement

RECENT_SESSIONS = 5
FREQUENCY_WEEKS = 4
WEIGHT_SERIES_DAYS = 90


def _measurements(user):
    return BodyMeasurement.objects.alive().filter(user=user)


def latest_measurement(user) -> BodyMeasurement | None:
    return _measurements(user).order_by("-measured_on", "-created_at").first()


def to_session_data(session: WorkoutSession) -> metrics.SessionData:
    """Requer exercícios e séries já carregados para evitar consultas repetidas."""
    return metrics.SessionData(
        id=str(session.id),
        local_date=session.local_date,
        active_seconds=session.active_seconds,
        workout_name=session.workout_name,
        exercises=tuple(
            metrics.ExerciseData(
                exercise_id=str(entry.exercise_id),
                name=entry.exercise_name,
                sets=tuple(
                    metrics.SetData(
                        reps=logged.reps,
                        load_kg=logged.load_kg,
                        duration_seconds=logged.duration_seconds,
                        completed=logged.is_completed,
                    )
                    for logged in entry.sets.all()
                ),
            )
            for entry in session.exercises.all()
        ),
    )


def _completed_between(user, start: date, end: date) -> list[metrics.SessionData]:
    queryset = sessions_for(user).filter(
        status=WorkoutSession.Status.COMPLETED, local_date__range=(start, end)
    )
    return [to_session_data(session) for session in queryset]


def _session_row(session: metrics.SessionData) -> dict:
    return {
        "id": session.id,
        "date": session.local_date.isoformat(),
        "workout_name": session.workout_name,
        **metrics.session_summary(session),
    }


def _weight_series(user, start: date, end: date) -> list[dict]:
    rows = _measurements(user).filter(measured_on__range=(start, end))
    return [
        {
            "id": str(row.id),
            "date": row.measured_on.isoformat(),
            "weight_kg": float(row.weight_kg),
            "version": row.version,
        }
        for row in rows.order_by("measured_on", "created_at")
    ]


def _weight_overview(user, today: date) -> dict:
    newest = list(_measurements(user).order_by("-measured_on", "-created_at")[:2])
    series = _weight_series(
        user, today - timedelta(days=WEIGHT_SERIES_DAYS), today + timedelta(days=1)
    )
    month_ago = (today - timedelta(days=30)).isoformat()
    month = [point for point in series if point["date"] >= month_ago]
    change = None
    if len(month) >= 2:
        change = round(month[-1]["weight_kg"] - month[0]["weight_kg"], 2)
    return {
        "latest_kg": float(newest[0].weight_kg) if newest else None,
        "previous_kg": float(newest[1].weight_kg) if len(newest) > 1 else None,
        "change_30_days_kg": change,
        "series": series,
    }


def dashboard(user, today: date) -> dict:
    start = metrics.week_start(today)
    frequency_start = start - timedelta(weeks=FREQUENCY_WEEKS - 1)
    recent = _completed_between(user, frequency_start, start + timedelta(days=6))
    this_week = [session for session in recent if session.local_date >= start]

    # Treinos avulsos e os do plano ativo.
    scheduled = list(
        workouts_for(user).filter(
            Q(plan__isnull=True) | Q(plan__is_active=True, plan__deleted_at__isnull=True)
        )
    )
    names = {str(workout.id): workout.name for workout in scheduled}
    today_ids, upcoming = metrics.schedule(
        [(str(workout.id), workout.weekdays) for workout in scheduled], today
    )

    completed = WorkoutSession.objects.alive().filter(
        user=user, status=WorkoutSession.Status.COMPLETED
    )
    done_today = {
        str(pk)
        for pk in completed.filter(local_date=today, workout__isnull=False).values_list(
            "workout_id", flat=True
        )
    }
    # order_by() vazio: a ordenação padrão anularia o distinct.
    training_dates = completed.order_by().values_list("local_date", flat=True).distinct()
    latest = sessions_for(user).filter(status=WorkoutSession.Status.COMPLETED)[:RECENT_SESSIONS]

    return {
        "today": today.isoformat(),
        "today_workouts": [
            {"id": key, "name": names[key], "completed": key in done_today} for key in today_ids
        ],
        "next_workout": (
            {
                "date": upcoming[0].isoformat(),
                "workouts": [{"id": key, "name": names[key]} for key in upcoming[1]],
            }
            if upcoming
            else None
        ),
        "week": {
            "start": start.isoformat(),
            "end": (start + timedelta(days=6)).isoformat(),
            "trained_days": sorted({s.local_date.isoformat() for s in this_week}),
            "planned_days": len({day for w in scheduled for day in w.weekdays}),
            **metrics.totals(this_week),
        },
        "total_completed": completed.count(),
        "streak_weeks": metrics.current_streak_weeks(list(training_dates), today),
        "frequency": metrics.weekly_series(recent, frequency_start, start + timedelta(days=6)),
        "weight": _weight_overview(user, today),
        "recent_sessions": [_session_row(to_session_data(session)) for session in latest],
    }


def history(user, start: date, end: date, exercise_id=None, compare: bool = False) -> dict:
    sessions = _completed_between(user, start, end)
    result = {
        "from": start.isoformat(),
        "to": end.isoformat(),
        "totals": metrics.totals(sessions),
        "weekly": metrics.weekly_series(sessions, start, end),
        "sessions": [_session_row(session) for session in sessions],
        "weight": _weight_series(user, start, end),
    }
    if exercise_id is not None:
        result["exercise"] = metrics.exercise_history(sessions, str(exercise_id))
    if compare:
        previous_start, previous_end = metrics.previous_period(start, end)
        before = _completed_between(user, previous_start, previous_end)
        comparison = {
            "from": previous_start.isoformat(),
            "to": previous_end.isoformat(),
            "totals": metrics.compare_totals(result["totals"], metrics.totals(before)),
        }
        if exercise_id is not None:
            comparison["exercise"] = metrics.exercise_history(before, str(exercise_id))
        result["comparison"] = comparison
    return result
