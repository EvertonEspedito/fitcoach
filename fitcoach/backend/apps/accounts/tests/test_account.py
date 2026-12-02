import pytest
from django.urls import reverse

from apps.accounts.models import Consent, User
from apps.conftest import PASSWORD
from apps.profiles.models import Profile
from apps.progress.models import BodyMeasurement
from apps.workouts.models import Workout, WorkoutSession

pytestmark = pytest.mark.django_db


def test_account_shows_own_data(auth):
    body = auth.get(reverse("account")).json()

    assert body["email"] == "ana@example.com"
    assert "password" not in body


def test_name_changes_without_password(auth, user):
    response = auth.patch(reverse("account"), {"name": "Ana Lima"})

    assert response.status_code == 200
    assert response.json()["name"] == "Ana Lima"


def test_email_change_requires_password(auth):
    denied = auth.patch(reverse("account"), {"email": "nova@example.com"})
    accepted = auth.patch(
        reverse("account"), {"email": "nova@example.com", "current_password": PASSWORD}
    )

    assert denied.status_code == 400
    assert denied.json()["error"]["code"] == "invalid_password"
    assert accepted.json()["email"] == "nova@example.com"


def test_cannot_take_username_of_another_user(auth, other_user):
    response = auth.patch(reverse("account"), {"username": "Bruno"})

    assert response.status_code == 400


def test_delete_account_requires_password(auth, user):
    response = auth.delete(reverse("account"), {"password": "errada"})

    assert response.status_code == 400
    assert User.objects.filter(pk=user.pk).exists()


def test_delete_account_removes_related_data(auth, user, exercise_id):
    sets = [{"reps_min": 10}]
    exercises = [{"exercise_id": exercise_id(), "sets": sets}]
    workout = auth.post(reverse("workout-list"), {"name": "A", "exercises": exercises})
    session = auth.post(reverse("session-list"), {"workout_id": workout.json()["id"]})
    auth.post(reverse("progress"), {"weight_kg": 70})
    auth.get(reverse("profile"))
    assert session.status_code == 201

    response = auth.delete(reverse("account"), {"password": PASSWORD})

    assert response.status_code == 204
    for model in (User, Profile, Workout, WorkoutSession, BodyMeasurement, Consent):
        assert model.objects.count() == 0, model.__name__
    assert auth.get(reverse("account")).status_code == 401


def test_terms_cannot_be_revoked(auth):
    response = auth.post(reverse("account-consents"), {"kind": "terms", "granted": False})

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "consent_not_revocable"


def test_optional_consent_can_be_granted_and_revoked(auth):
    url = reverse("account-consents")

    granted = auth.post(url, {"kind": "ai_processing", "granted": True}).json()
    revoked = auth.post(url, {"kind": "ai_processing", "granted": False}).json()

    assert {c["kind"]: c["granted"] for c in granted}["ai_processing"] is True
    assert {c["kind"]: c["granted"] for c in revoked}["ai_processing"] is False
