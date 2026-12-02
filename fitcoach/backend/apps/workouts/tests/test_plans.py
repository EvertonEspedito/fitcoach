import pytest
from django.urls import reverse

pytestmark = pytest.mark.django_db


def new_plan(client, **data):
    response = client.post(reverse("plan-list"), {"name": "Plano", **data})
    assert response.status_code == 201, response.json()
    return response.json()


def detail(plan):
    return reverse("plan-detail", args=[plan["id"]])


def test_only_one_plan_stays_active(auth):
    first = new_plan(auth, is_active=True)
    second = new_plan(auth, is_active=True)

    assert second["is_active"] is True
    old = auth.get(detail(first)).json()
    assert old["is_active"] is False
    assert old["version"] == 2

    reactivated = auth.patch(detail(first), {"version": 2, "is_active": True})
    assert reactivated.status_code == 200
    assert auth.get(detail(second)).json()["is_active"] is False


def test_plan_lists_its_workouts(auth):
    plan = new_plan(auth)
    workout = auth.post(reverse("workout-list"), {"name": "A", "plan_id": plan["id"]}).json()

    assert auth.get(detail(plan)).json()["workout_ids"] == [workout["id"]]


def test_delete_plan_keeps_workouts_by_default(auth):
    plan = new_plan(auth)
    workout = auth.post(reverse("workout-list"), {"name": "A", "plan_id": plan["id"]}).json()

    assert auth.delete(detail(plan)).status_code == 204

    kept = auth.get(reverse("workout-detail", args=[workout["id"]])).json()
    assert kept["plan_id"] is None
    assert kept["version"] == 2


def test_delete_plan_with_workouts(auth):
    plan = new_plan(auth)
    auth.post(reverse("workout-list"), {"name": "A", "plan_id": plan["id"]})

    assert auth.delete(detail(plan) + "?delete_workouts=true").status_code == 204

    assert auth.get(reverse("workout-list")).json()["count"] == 0


def test_cannot_use_plan_of_another_user(auth, other_auth):
    plan = new_plan(auth)

    response = other_auth.post(reverse("workout-list"), {"name": "A", "plan_id": plan["id"]})

    assert response.status_code == 400
    assert other_auth.get(detail(plan)).status_code == 404
