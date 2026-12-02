import uuid

import pytest
from django.urls import reverse

pytestmark = pytest.mark.django_db

TODAY = "2026-03-11"  # quarta-feira


def weigh(client, **data):
    return client.post(reverse("progress"), data)


def detail(measurement):
    return reverse("measurement-detail", args=[measurement["id"]])


def completed_session(client, day, exercise, reps, load, **extra):
    data = {
        "status": "completed",
        "local_date": day,
        "started_at": f"{day}T15:00:00Z",
        "ended_at": f"{day}T16:00:00Z",
        "active_seconds": 1800,
        "exercises": [
            {
                "exercise_id": exercise,
                "sets": [{"reps": reps, "load_kg": load, "is_completed": True}],
            }
        ],
        **extra,
    }
    response = client.post(reverse("session-list"), data)
    assert response.status_code == 201, response.json()
    return response.json()


def test_create_update_and_delete_measurement(auth):
    created = weigh(auth, weight_kg=70.4, measured_on="2026-03-01")
    measurement = created.json()

    updated = auth.patch(detail(measurement), {"version": 1, "weight_kg": 70})
    stale = auth.patch(detail(measurement), {"version": 1, "weight_kg": 90})
    removed = auth.delete(detail(measurement) + "?version=2")

    assert created.status_code == 201
    assert updated.json()["weight_kg"] == 70.0
    assert stale.status_code == 409
    assert removed.status_code == 204
    assert auth.get(reverse("progress")).json()["weight"]["latest_kg"] is None


@pytest.mark.parametrize(
    "data",
    [
        {},
        {"weight_kg": 10},
        {"weight_kg": 500},
        {"weight_kg": 70, "measured_on": "2099-01-01"},
    ],
)
def test_invalid_measurement(auth, data):
    assert weigh(auth, **data).status_code == 400


def test_measurement_id_cannot_be_reused(auth):
    identifier = str(uuid.uuid4())
    weigh(auth, id=identifier, weight_kg=70)

    assert weigh(auth, id=identifier, weight_kg=70).status_code == 409


def test_measurements_are_private(auth, other_auth):
    measurement = weigh(auth, weight_kg=70).json()

    assert other_auth.delete(detail(measurement)).status_code == 404
    assert other_auth.get(reverse("progress")).json()["weight"]["series"] == []


def test_empty_dashboard(auth):
    body = auth.get(reverse("progress"), {"today": TODAY}).json()

    assert body["today_workouts"] == []
    assert body["next_workout"] is None
    assert body["total_completed"] == 0
    assert body["streak_weeks"] == 0
    assert len(body["frequency"]) == 4


def test_dashboard_summarizes_the_week(auth, exercise_id):
    workout = auth.post(reverse("workout-list"), {"name": "A", "weekdays": [2, 4]}).json()
    completed_session(auth, TODAY, exercise_id(), 10, 50, workout_id=workout["id"])
    completed_session(auth, "2026-03-04", exercise_id(), 10, 40)
    weigh(auth, weight_kg=72, measured_on="2026-03-01")
    weigh(auth, weight_kg=71, measured_on="2026-03-10")

    body = auth.get(reverse("progress"), {"today": TODAY}).json()

    assert body["today_workouts"] == [{"id": workout["id"], "name": "A", "completed": True}]
    assert body["next_workout"]["date"] == "2026-03-13"
    assert body["week"]["sessions"] == 1
    assert body["week"]["volume_kg"] == 500.0
    assert body["week"]["planned_days"] == 2
    assert body["total_completed"] == 2
    assert body["streak_weeks"] == 2
    assert body["weight"]["latest_kg"] == 71.0
    assert body["weight"]["change_30_days_kg"] == -1.0
    assert [row["date"] for row in body["recent_sessions"]] == [TODAY, "2026-03-04"]


def test_dashboard_ignores_inactive_plans(auth):
    plan = auth.post(reverse("plan-list"), {"name": "Antigo"}).json()
    auth.post(reverse("workout-list"), {"name": "A", "weekdays": [2], "plan_id": plan["id"]})

    body = auth.get(reverse("progress"), {"today": TODAY}).json()

    assert body["today_workouts"] == []


def test_history_compares_periods(auth, exercise_id):
    exercise = exercise_id()
    completed_session(auth, "2026-03-03", exercise, 10, 40)
    completed_session(auth, "2026-03-10", exercise, 10, 60)
    params = {
        "from": "2026-03-08",
        "to": "2026-03-14",
        "compare": "true",
        "exercise_id": exercise,
    }

    body = auth.get(reverse("progress-history"), params).json()

    assert body["totals"]["volume_kg"] == 600.0
    assert body["comparison"]["from"] == "2026-03-01"
    assert body["comparison"]["totals"]["volume_kg"]["change_percent"] == 50.0
    assert body["exercise"][0]["estimated_1rm_kg"] == 80.0
    assert body["comparison"]["exercise"][0]["best_load_kg"] == 40.0


def test_history_has_default_period(auth):
    response = auth.get(reverse("progress-history"))

    assert response.status_code == 200
    assert response.json()["sessions"] == []
    assert "comparison" not in response.json()


@pytest.mark.parametrize(
    "params",
    [
        {"from": "2026-03-10", "to": "2026-03-01"},
        {"from": "2020-01-01", "to": "2026-01-01"},
        {"to": "0001-01-01"},
        {"from": "ontem"},
    ],
)
def test_history_rejects_bad_periods(auth, params):
    assert auth.get(reverse("progress-history"), params).status_code == 400
