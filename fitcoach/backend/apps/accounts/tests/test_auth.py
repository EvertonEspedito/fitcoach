from datetime import timedelta

import pytest
from django.urls import reverse
from rest_framework.test import APIClient
from rest_framework.throttling import ScopedRateThrottle

from apps.accounts.models import User
from apps.conftest import PASSWORD
from apps.core.dates import local_today

pytestmark = pytest.mark.django_db


def registration(**changes):
    return {
        "name": "Carla Souza",
        "username": "carla",
        "email": "Carla@Example.com",
        "password": PASSWORD,
        "birth_date": "1990-02-01",
        "accept_terms": True,
        **changes,
    }


def login(api, email="ana@example.com", password=PASSWORD):
    return api.post(reverse("auth-login"), {"email": email, "password": password})


def bearer(access):
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    return client


def test_register_creates_user_tokens_and_consents(api):
    response = api.post(reverse("auth-register"), registration())

    assert response.status_code == 201
    body = response.json()
    assert body["access"] and body["refresh"]
    assert body["user"]["email"] == "carla@example.com"
    assert "password" not in body["user"]
    user = User.objects.get(username="carla")
    assert user.password != PASSWORD
    assert user.check_password(PASSWORD)
    assert set(user.consents.values_list("kind", flat=True)) == {"terms", "privacy"}


def test_passwords_use_argon2(settings):
    settings.PASSWORD_HASHERS = ["django.contrib.auth.hashers.Argon2PasswordHasher"]
    user = User.objects.create_user(
        email="a@example.com", username="argon", name="A", password=PASSWORD
    )
    assert user.password.startswith("argon2")


@pytest.mark.parametrize(
    ("changes", "field"),
    [
        ({"birth_date": str(local_today() - timedelta(days=365 * 17))}, "birth_date"),
        ({"accept_terms": False}, "accept_terms"),
        ({"password": "12345678"}, "password"),
        ({"username": "nome com espaço"}, "username"),
        ({"email": "invalido"}, "email"),
    ],
)
def test_register_validates_input(api, changes, field):
    response = api.post(reverse("auth-register"), registration(**changes))

    assert response.status_code == 400
    error = response.json()["error"]
    assert error["code"] == "validation_error"
    assert field in error["details"]
    assert User.objects.count() == 0


@pytest.mark.parametrize(
    ("changes", "field"),
    [({"email": "ANA@example.com"}, "email"), ({"username": "ANA"}, "username")],
)
def test_register_rejects_duplicates_ignoring_case(api, user, changes, field):
    response = api.post(reverse("auth-register"), registration(**changes))

    assert response.status_code == 400
    assert field in response.json()["error"]["details"]


def test_login_ignores_email_case(api, user):
    response = login(api, email="  ANA@Example.com ")

    assert response.status_code == 200
    assert response.json()["user"]["username"] == "ana"


def test_login_rejects_wrong_password(api, user):
    response = login(api, password="senha-errada")

    assert response.status_code == 401
    assert response.json()["error"]["message"] == "E-mail ou senha incorretos."


def test_refresh_rotates_and_blocks_reuse(api, user):
    first = login(api).json()["refresh"]

    rotated = api.post(reverse("auth-refresh"), {"refresh": first})
    reused = api.post(reverse("auth-refresh"), {"refresh": first})

    assert rotated.status_code == 200
    assert rotated.json()["refresh"] != first
    assert reused.status_code == 401


def test_logout_invalidates_refresh_token(api, user):
    tokens = login(api).json()

    response = bearer(tokens["access"]).post(reverse("auth-logout"), {"refresh": tokens["refresh"]})

    assert response.status_code == 204
    again = api.post(reverse("auth-refresh"), {"refresh": tokens["refresh"]})
    assert again.status_code == 401


def test_logout_refuses_token_of_another_account(api, user, other_auth):
    refresh = login(api).json()["refresh"]

    response = other_auth.post(reverse("auth-logout"), {"refresh": refresh})

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "invalid_token"
    assert api.post(reverse("auth-refresh"), {"refresh": refresh}).status_code == 200


def test_password_change_revokes_previous_sessions(api, user):
    old = login(api).json()
    rotated = api.post(reverse("auth-refresh"), {"refresh": old["refresh"]}).json()

    response = bearer(rotated["access"]).post(
        reverse("password-change"),
        {"current_password": PASSWORD, "new_password": "Outra-Senha-9182"},
    )

    assert response.status_code == 200
    assert bearer(old["access"]).get(reverse("account")).status_code == 401
    stale = api.post(reverse("auth-refresh"), {"refresh": rotated["refresh"]})
    assert stale.status_code == 401
    assert bearer(response.json()["access"]).get(reverse("account")).status_code == 200


def test_password_change_requires_current_password(auth):
    response = auth.post(
        reverse("password-change"),
        {"current_password": "errada", "new_password": "Outra-Senha-9182"},
    )

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "invalid_password"


def test_login_is_rate_limited(api, user, monkeypatch):
    monkeypatch.setitem(ScopedRateThrottle.THROTTLE_RATES, "login", "2/min")

    statuses = [login(api, password="errada").status_code for _ in range(3)]

    assert statuses == [401, 401, 429]
