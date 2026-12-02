import uuid

import pytest
from django.urls import reverse

pytestmark = pytest.mark.django_db


@pytest.fixture
def workout(auth, exercise_id):
    data = {
        "name": "Treino A",
        "exercises": [
            {
                "exercise_id": exercise_id(),
                "sets": [{"reps_min": 8, "load_kg": 50}, {"reps_min": 8, "load_kg": 50}],
            }
        ],
    }
    return auth.post(reverse("workout-list"), data).json()


def start(client, **data):
    response = client.post(reverse("session-list"), data)
    assert response.status_code == 201, response.json()
    return response.json()


def url(session):
    return reverse("session-detail", args=[session["id"]])


def done_set(identifier, reps=10, load=50):
    return {"id": identifier, "reps": reps, "load_kg": load, "is_completed": True}


def test_session_from_workout_copies_plan(auth, workout):
    session = start(auth, workout_id=workout["id"])

    assert session["status"] == "in_progress"
    assert session["workout_name"] == "Treino A"
    sets = session["exercises"][0]["sets"]
    assert [item["reps"] for item in sets] == [8, 8]
    assert session["summary"]["sets"] == 0


def test_record_pause_and_complete(auth, workout):
    session = start(auth, workout_id=workout["id"])
    entry = session["exercises"][0]
    set_id = str(uuid.uuid4())
    exercises = [{"exercise_id": entry["exercise_id"], "sets": [done_set(set_id)]}]

    paused = auth.patch(
        url(session),
        {"version": 1, "status": "paused", "exercises": exercises, "active_seconds": 600},
    ).json()
    finished = auth.patch(
        url(session), {"version": 2, "status": "completed", "active_seconds": 900}
    ).json()

    assert paused["status"] == "paused"
    assert finished["ended_at"]
    assert finished["summary"] == {
        "active_seconds": 900,
        "sets": 1,
        "reps": 10,
        "volume_kg": 500.0,
        "exercises_completed": 1,
    }


def test_completion_time_is_preserved_when_resaved(auth, exercise_id):
    set_id = str(uuid.uuid4())
    exercises = [{"exercise_id": exercise_id(), "sets": [done_set(set_id)]}]
    session = start(auth, exercises=exercises)
    first = session["exercises"][0]["sets"][0]["completed_at"]

    saved = auth.patch(url(session), {"version": 1, "exercises": exercises}).json()

    assert first
    assert saved["exercises"][0]["sets"][0]["completed_at"] == first


def test_completed_session_cannot_reopen_but_can_be_corrected(auth, exercise_id):
    session = start(auth, status="completed")

    reopened = auth.patch(url(session), {"version": 1, "status": "in_progress"})
    corrected = auth.patch(
        url(session),
        {
            "version": 1,
            "exercises": [{"exercise_id": exercise_id(), "sets": [done_set(str(uuid.uuid4()))]}],
        },
    )

    assert reopened.status_code == 400
    assert reopened.json()["error"]["code"] == "invalid_status_transition"
    assert corrected.status_code == 200
    assert corrected.json()["summary"]["sets"] == 1


def test_history_survives_workout_changes(auth, workout):
    session = start(auth, workout_id=workout["id"])
    detail = reverse("workout-detail", args=[workout["id"]])
    auth.patch(detail, {"version": 1, "name": "Outro nome"})
    auth.delete(detail)

    assert auth.get(url(session)).json()["workout_name"] == "Treino A"


def test_local_date_uses_user_time_zone(auth):
    session = start(auth, started_at="2026-03-10T01:00:00Z")

    assert session["local_date"] == "2026-03-09"


@pytest.mark.parametrize(
    "data",
    [
        {"started_at": "2026-03-10T12:00:00Z", "ended_at": "2026-03-10T11:00:00Z"},
        {"local_date": "2099-01-01"},
        {"active_seconds": 90000},
        {"status": "unknown"},
        {"workout_id": "00000000-0000-0000-0000-000000000000"},
    ],
)
def test_invalid_session_is_rejected(auth, data):
    assert auth.post(reverse("session-list"), data).status_code == 400


def test_completed_set_needs_a_result(auth, exercise_id):
    exercises = [{"exercise_id": exercise_id(), "sets": [{"is_completed": True}]}]

    assert auth.post(reverse("session-list"), {"exercises": exercises}).status_code == 400


def test_resending_a_session_does_not_duplicate(auth):
    identifier = str(uuid.uuid4())
    start(auth, id=identifier)

    again = auth.post(reverse("session-list"), {"id": identifier})

    assert again.status_code == 409
    assert auth.get(reverse("session-list")).json()["count"] == 1


def test_filters(auth):
    start(auth, local_date="2026-03-01", status="completed")
    start(auth, local_date="2026-04-01")

    def count(**params):
        return auth.get(reverse("session-list"), params).json()["count"]

    assert count(status="completed") == 1
    assert count(**{"from": "2026-03-15"}) == 1
    assert count(to="2026-02-01") == 0


def test_sessions_are_private(auth, other_auth):
    session = start(auth)

    assert other_auth.get(url(session)).status_code == 404
    assert other_auth.patch(url(session), {"version": 1, "notes": "x"}).status_code == 404
    assert other_auth.get(reverse("session-list")).json()["count"] == 0


def test_delete_session(auth):
    session = start(auth)

    assert auth.delete(url(session) + "?version=1").status_code == 204
    assert auth.get(url(session)).status_code == 404
