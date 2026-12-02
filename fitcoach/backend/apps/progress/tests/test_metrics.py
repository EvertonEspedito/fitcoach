"""Cálculos de evolução. Não depende do Django."""

from datetime import date
from decimal import Decimal

import pytest

from apps.progress import metrics
from apps.progress.metrics import ExerciseData, SessionData, SetData


def session(day, sets, identifier="s", seconds=600):
    exercise = ExerciseData("supino", "Supino", tuple(sets))
    return SessionData(identifier, day, seconds, "A", (exercise,))


def lift(reps, load, completed=True):
    return SetData(reps=reps, load_kg=Decimal(load), completed=completed)


def test_totals_count_only_completed_sets():
    data = session(date(2026, 3, 9), [lift(10, "50"), lift(8, "55"), lift(8, "99", False)])

    assert metrics.totals([data]) == {
        "sessions": 1,
        "active_seconds": 600,
        "sets": 2,
        "reps": 18,
        "volume_kg": 940.0,
    }


def test_sets_without_load_add_no_volume():
    data = session(date(2026, 3, 9), [SetData(reps=15), SetData(duration_seconds=30)])

    result = metrics.session_summary(data)

    assert result["volume_kg"] == 0.0
    assert result["sets"] == 2
    assert result["exercises_completed"] == 1
    assert "sessions" not in result


def test_week_starts_on_monday():
    assert metrics.week_start(date(2026, 3, 15)) == date(2026, 3, 9)
    assert metrics.week_start(date(2026, 3, 9)) == date(2026, 3, 9)


def test_weekly_series_includes_empty_weeks():
    series = metrics.weekly_series(
        [session(date(2026, 3, 17), [lift(5, "10")])], date(2026, 3, 4), date(2026, 3, 22)
    )

    assert [row["week_start"] for row in series] == ["2026-03-02", "2026-03-09", "2026-03-16"]
    assert [row["sessions"] for row in series] == [0, 0, 1]


@pytest.mark.parametrize(
    ("dates", "expected"),
    [
        ([], 0),
        ([date(2026, 3, 18)], 1),
        ([date(2026, 3, 11), date(2026, 3, 4)], 2),
        ([date(2026, 3, 18), date(2026, 3, 4)], 1),
        ([date(2026, 3, 4)], 0),
        ([date(2026, 3, 30)], 0),
    ],
)
def test_streak(dates, expected):
    assert metrics.current_streak_weeks(dates, date(2026, 3, 18)) == expected


@pytest.mark.parametrize(
    ("load", "reps", "expected"),
    [
        ("100", 1, Decimal("100.0")),
        ("100", 10, Decimal("133.3")),
        ("60", 6, Decimal("72.0")),
        ("100", 13, None),
        ("100", 0, None),
        ("0", 5, None),
        (None, 5, None),
    ],
)
def test_one_rep_max(load, reps, expected):
    value = Decimal(load) if load is not None else None

    assert metrics.estimated_one_rep_max(value, reps) == expected


def test_exercise_history_is_chronological():
    later = session(date(2026, 3, 10), [lift(5, "70")], "b")
    earlier = session(date(2026, 3, 3), [lift(5, "60"), lift(8, "50")], "a")
    skipped = session(date(2026, 3, 5), [lift(5, "90", False)], "c")

    history = metrics.exercise_history([later, earlier, skipped], "supino")

    assert [row["session_id"] for row in history] == ["a", "b"]
    assert history[0]["best_load_kg"] == 60.0
    assert history[0]["volume_kg"] == 700.0
    assert history[1]["estimated_1rm_kg"] == 81.7
    assert metrics.exercise_history([later], "outro") == []


def test_percent_change():
    assert metrics.percent_change(150, 100) == 50.0
    assert metrics.percent_change(50, 100) == -50.0
    assert metrics.percent_change(10, 0) is None


def test_previous_period_has_same_length():
    assert metrics.previous_period(date(2026, 3, 8), date(2026, 3, 14)) == (
        date(2026, 3, 1),
        date(2026, 3, 7),
    )


def test_schedule_finds_today_and_next():
    wednesday = date(2026, 3, 11)
    workouts = [("a", [2, 4]), ("b", [4])]

    today, upcoming = metrics.schedule(workouts, wednesday)

    assert today == ["a"]
    assert upcoming == (date(2026, 3, 13), ["a", "b"])


def test_schedule_wraps_to_next_week():
    wednesday = date(2026, 3, 11)

    assert metrics.schedule([("a", [2])], wednesday) == (["a"], (date(2026, 3, 18), ["a"]))
    assert metrics.schedule([("a", [])], wednesday) == ([], None)
