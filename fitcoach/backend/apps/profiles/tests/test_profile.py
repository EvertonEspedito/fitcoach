import pytest
from django.urls import reverse

from apps.progress.models import BodyMeasurement

pytestmark = pytest.mark.django_db

COMPLETE = {
    "height_cm": 170,
    "weight_kg": 68.5,
    "goal": "strength",
    "experience": "beginner",
    "days_per_week": 3,
    "session_minutes": 45,
    "equipment": ["peso-corporal", "halteres"],
    "complete_onboarding": True,
}


def patch(client, **data):
    version = client.get(reverse("profile")).json()["version"]
    return client.patch(reverse("profile"), {"version": version, **data})


def test_profile_is_created_on_first_access(auth):
    body = auth.get(reverse("profile")).json()

    assert body["version"] == 1
    assert body["onboarding_completed"] is False
    assert body["birth_date"] == "1995-05-10"


def test_complete_onboarding(auth, catalog):
    response = patch(auth, **COMPLETE)

    assert response.status_code == 200, response.json()
    body = response.json()
    assert body["onboarding_completed"] is True
    assert body["weight_kg"] == 68.5
    assert sorted(body["equipment"]) == ["halteres", "peso-corporal"]
    assert body["version"] == 2


def test_incomplete_onboarding_saves_nothing(auth):
    response = patch(auth, weight_kg=70, complete_onboarding=True)

    error = response.json()["error"]
    assert response.status_code == 400
    assert error["code"] == "onboarding_incomplete"
    assert "height_cm" in error["details"]["missing_fields"]
    assert BodyMeasurement.objects.count() == 0


def test_update_requires_version(auth):
    response = auth.patch(reverse("profile"), {"height_cm": 180})

    assert response.status_code == 400
    assert "version" in response.json()["error"]["details"]


def test_stale_version_is_a_conflict(auth):
    patch(auth, height_cm=180)

    response = auth.patch(reverse("profile"), {"version": 1, "height_cm": 160})

    assert response.status_code == 409
    assert response.json()["error"]["details"] == {"current_version": 2}


def test_same_day_weight_does_not_duplicate(auth):
    patch(auth, weight_kg=70)
    patch(auth, weight_kg=71)

    measurement = BodyMeasurement.objects.get()
    assert float(measurement.weight_kg) == 71.0


def test_limitations_need_consent(auth):
    response = patch(auth, limitations="Dor no joelho")

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "consent_required"


def test_revoking_health_consent_erases_limitations(auth):
    url = reverse("account-consents")
    auth.post(url, {"kind": "health_data", "granted": True})
    saved = patch(auth, limitations="Dor no joelho").json()

    auth.post(url, {"kind": "health_data", "granted": False})

    body = auth.get(reverse("profile")).json()
    assert saved["limitations"] == "Dor no joelho"
    assert body["limitations"] == ""
    assert body["version"] == saved["version"] + 1


@pytest.mark.parametrize(
    "data",
    [
        {"height_cm": 20},
        {"weight_kg": 5},
        {"days_per_week": 8},
        {"goal": "outro"},
        {"equipment": ["inexistente"]},
        {"birth_date": "2020-01-01"},
    ],
)
def test_invalid_values_are_rejected(auth, data):
    response = patch(auth, **data)

    assert response.status_code == 400


def test_each_user_has_its_own_profile(auth, other_auth):
    patch(auth, height_cm=180)

    assert other_auth.get(reverse("profile")).json()["height_cm"] is None
