import uuid

import pytest
from django.urls import reverse

from apps.exercises.models import Exercise
from apps.workouts.models import Workout

pytestmark = pytest.mark.django_db


@pytest.fixture
def payload(exercise_id):
    def build(**changes):
        return {
            "name": "Treino A",
            "weekdays": [4, 0, 0],
            "exercises": [
                {
                    "exercise_id": exercise_id("supino-reto-barra"),
                    "rest_seconds": 120,
                    "sets": [{"reps_min": 8, "reps_max": 10, "load_kg": 40}, {"reps_min": 8}],
                },
                {"exercise_id": exercise_id("prancha"), "sets": [{"duration_seconds": 30}]},
            ],
            **changes,
        }

    return build


def create(client, data):
    response = client.post(reverse("workout-list"), data)
    assert response.status_code == 201, response.json()
    return response.json()


def url(workout):
    return reverse("workout-detail", args=[workout["id"]])


def test_create_keeps_order_and_normalizes(auth, payload):
    workout = create(auth, payload())

    assert workout["weekdays"] == [0, 4]
    assert [item["order"] for item in workout["exercises"]] == [0, 1]
    first = workout["exercises"][0]
    assert first["exercise_name"] == "Supino reto com barra"
    assert first["sets"][0]["load_kg"] == 40.0
    assert first["sets"][1]["reps_max"] == 8
    assert workout["version"] == 1


def test_client_generated_id_cannot_be_reused(auth, payload):
    identifier = str(uuid.uuid4())
    create(auth, payload(id=identifier))

    again = auth.post(reverse("workout-list"), payload(id=identifier))

    assert again.status_code == 409
    assert again.json()["error"]["code"] == "id_conflict"
    assert Workout.objects.count() == 1


@pytest.mark.parametrize(
    "sets",
    [
        [],
        [{}],
        [{"reps_min": 10, "duration_seconds": 30}],
        [{"reps_min": 12, "reps_max": 8}],
        [{"reps_min": 8, "load_kg": -1}],
    ],
)
def test_invalid_sets_are_rejected(auth, exercise_id, sets):
    data = {"name": "A", "exercises": [{"exercise_id": exercise_id(), "sets": sets}]}

    response = auth.post(reverse("workout-list"), data)

    assert response.status_code == 400
    assert Workout.objects.count() == 0


@pytest.mark.parametrize("changes", [{"name": ""}, {"weekdays": [7]}])
def test_invalid_workout_fields(auth, payload, changes):
    assert auth.post(reverse("workout-list"), payload(**changes)).status_code == 400


def test_unknown_exercise_is_rejected(auth, catalog):
    data = {
        "name": "A",
        "exercises": [{"exercise_id": str(uuid.uuid4()), "sets": [{"reps_min": 8}]}],
    }

    assert auth.post(reverse("workout-list"), data).status_code == 400


def test_repeated_ids_in_payload_are_rejected(auth, exercise_id):
    identifier = str(uuid.uuid4())
    entry = {"id": identifier, "exercise_id": exercise_id(), "sets": [{"reps_min": 8}]}

    response = auth.post(reverse("workout-list"), {"name": "A", "exercises": [entry, entry]})

    assert response.status_code == 400


def test_rename_keeps_exercises(auth, payload):
    workout = create(auth, payload())

    response = auth.patch(url(workout), {"version": 1, "name": "Treino B"})

    body = response.json()
    assert response.status_code == 200, body
    assert body["name"] == "Treino B"
    assert body["version"] == 2
    assert len(body["exercises"]) == 2
    assert body["weekdays"] == [0, 4]


def test_reorder_and_remove_exercises(auth, payload):
    workout = create(auth, payload())
    reordered = [
        {"id": item["id"], "exercise_id": item["exercise_id"], "sets": item["sets"]}
        for item in reversed(workout["exercises"])
    ]
    for item in reordered:
        item["sets"] = [
            {key: value for key, value in entry.items() if key != "order"} for entry in item["sets"]
        ]

    moved = auth.patch(url(workout), {"version": 1, "exercises": reordered}).json()
    shorter = auth.patch(url(workout), {"version": 2, "exercises": reordered[:1]}).json()

    assert [item["id"] for item in moved["exercises"]] == [item["id"] for item in reordered]
    assert len(shorter["exercises"]) == 1


def test_stale_update_is_a_conflict(auth, payload):
    workout = create(auth, payload())
    auth.patch(url(workout), {"version": 1, "name": "Novo"})

    response = auth.patch(url(workout), {"version": 1, "name": "Antigo"})

    assert response.status_code == 409
    assert response.json()["error"]["code"] == "version_conflict"
    assert auth.get(url(workout)).json()["name"] == "Novo"


def test_delete_is_logical_and_checks_version(auth, payload):
    workout = create(auth, payload())

    stale = auth.delete(url(workout) + "?version=9")
    removed = auth.delete(url(workout) + "?version=1")

    assert stale.status_code == 409
    assert removed.status_code == 204
    assert auth.get(url(workout)).status_code == 404
    assert Workout.objects.get().deleted_at is not None


def test_other_user_cannot_see_or_change(auth, other_auth, payload):
    workout = create(auth, payload())

    assert other_auth.get(reverse("workout-list")).json()["count"] == 0
    assert other_auth.get(url(workout)).status_code == 404
    assert other_auth.patch(url(workout), {"version": 1, "name": "x"}).status_code == 404
    assert other_auth.delete(url(workout)).status_code == 404


def test_inactive_exercise_can_stay_but_not_be_added(auth, payload, exercise_id):
    workout = create(auth, payload())
    Exercise.objects.filter(pk=exercise_id("prancha")).update(is_active=False)
    entry = {"exercise_id": exercise_id("prancha"), "sets": [{"duration_seconds": 40}]}

    kept = auth.patch(url(workout), {"version": 1, "exercises": [entry]})
    added = auth.post(reverse("workout-list"), {"name": "C", "exercises": [entry]})

    assert kept.status_code == 200
    assert added.status_code == 400
