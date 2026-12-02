"""Cálculos de evolução. Funções puras, sem dependência do Django."""

from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import ROUND_HALF_UP, Decimal

# Acima disso a estimativa de carga máxima perde confiabilidade.
MAX_REPS_FOR_ESTIMATE = 12


@dataclass(frozen=True)
class SetData:
    reps: int | None = None
    load_kg: Decimal | None = None
    duration_seconds: int | None = None
    completed: bool = True


@dataclass(frozen=True)
class ExerciseData:
    exercise_id: str
    name: str
    sets: tuple[SetData, ...] = ()


@dataclass(frozen=True)
class SessionData:
    id: str
    local_date: date
    active_seconds: int = 0
    workout_name: str = ""
    exercises: tuple[ExerciseData, ...] = ()


def _completed(sets: Iterable[SetData]) -> list[SetData]:
    return [item for item in sets if item.completed]


def _volume(sets: Iterable[SetData]) -> Decimal:
    """Soma de carga x repetições."""
    return sum(
        (s.load_kg * s.reps for s in sets if s.load_kg is not None and s.reps is not None),
        Decimal("0"),
    )


def totals(sessions: Sequence[SessionData]) -> dict:
    done = [
        item
        for session in sessions
        for exercise in session.exercises
        for item in _completed(exercise.sets)
    ]
    return {
        "sessions": len(sessions),
        "active_seconds": sum(session.active_seconds for session in sessions),
        "sets": len(done),
        "reps": sum(item.reps or 0 for item in done),
        "volume_kg": float(_volume(done)),
    }


def session_summary(session: SessionData) -> dict:
    result = totals([session])
    del result["sessions"]
    result["exercises_completed"] = sum(
        1 for exercise in session.exercises if _completed(exercise.sets)
    )
    return result


def week_start(day: date) -> date:
    """Segunda-feira da semana."""
    return day - timedelta(days=day.weekday())


def weekly_series(sessions: Sequence[SessionData], start: date, end: date) -> list[dict]:
    """Uma linha por semana do período, inclusive semanas sem treino."""
    grouped: dict[date, list[SessionData]] = {}
    for session in sessions:
        if start <= session.local_date <= end:
            grouped.setdefault(week_start(session.local_date), []).append(session)
    series = []
    cursor = week_start(start)
    while cursor <= end:
        series.append({"week_start": cursor.isoformat(), **totals(grouped.get(cursor, []))})
        cursor += timedelta(days=7)
    return series


def current_streak_weeks(dates: Iterable[date], today: date) -> int:
    """Semanas seguidas com treino. A semana atual vazia não quebra a sequência."""
    weeks = {week_start(day) for day in dates if day <= today}
    cursor = week_start(today)
    if cursor not in weeks:
        cursor -= timedelta(days=7)
    streak = 0
    while cursor in weeks:
        streak += 1
        cursor -= timedelta(days=7)
    return streak


def estimated_one_rep_max(load_kg: Decimal | None, reps: int | None) -> Decimal | None:
    """Estimativa de 1RM pela fórmula de Epley."""
    if load_kg is None or reps is None or load_kg <= 0:
        return None
    if not 1 <= reps <= MAX_REPS_FOR_ESTIMATE:
        return None
    value = load_kg if reps == 1 else load_kg * (1 + Decimal(reps) / Decimal(30))
    return value.quantize(Decimal("0.1"), rounding=ROUND_HALF_UP)


def exercise_history(sessions: Sequence[SessionData], exercise_id: str) -> list[dict]:
    history = []
    for session in sorted(sessions, key=lambda item: (item.local_date, item.id)):
        done = [
            item
            for exercise in session.exercises
            if exercise.exercise_id == exercise_id
            for item in _completed(exercise.sets)
        ]
        if not done:
            continue
        loads = [item.load_kg for item in done if item.load_kg is not None]
        estimates = [
            value
            for value in (estimated_one_rep_max(item.load_kg, item.reps) for item in done)
            if value is not None
        ]
        history.append(
            {
                "session_id": session.id,
                "date": session.local_date.isoformat(),
                "sets": len(done),
                "total_reps": sum(item.reps or 0 for item in done),
                "total_duration_seconds": sum(item.duration_seconds or 0 for item in done),
                "volume_kg": float(_volume(done)),
                "best_load_kg": float(max(loads)) if loads else None,
                "estimated_1rm_kg": float(max(estimates)) if estimates else None,
            }
        )
    return history


def percent_change(current: float, previous: float) -> float | None:
    """Sem base anterior não há percentual."""
    if not previous:
        return None
    return round((current - previous) / previous * 100, 1)


def compare_totals(current: dict, previous: dict) -> dict:
    return {
        key: {
            "current": current[key],
            "previous": previous[key],
            "change_percent": percent_change(current[key], previous[key]),
        }
        for key in current
    }


def previous_period(start: date, end: date) -> tuple[date, date]:
    """Período de mesma duração imediatamente anterior."""
    length = end - start
    previous_end = start - timedelta(days=1)
    return previous_end - length, previous_end


def schedule(
    workouts: Sequence[tuple[str, Sequence[int]]], today: date
) -> tuple[list[str], tuple[date, list[str]] | None]:
    """Treinos de hoje e o próximo dia com treino nos sete dias seguintes."""

    def on(day: date) -> list[str]:
        return [key for key, weekdays in workouts if day.weekday() in weekdays]

    for offset in range(1, 8):
        day = today + timedelta(days=offset)
        keys = on(day)
        if keys:
            return on(today), (day, keys)
    return on(today), None
