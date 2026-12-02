import pytest

pytestmark = pytest.mark.django_db

PROTECTED = [
    "profile",
    "account",
    "account-consents",
    "exercise-list",
    "exercise-categories",
    "exercise-equipment",
    "workout-list",
    "plan-list",
    "session-list",
    "progress",
    "progress-history",
]


def test_health_is_public(api):
    from django.urls import reverse

    response = api.get(reverse("health"))
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


@pytest.mark.parametrize("name", PROTECTED)
def test_protected_routes_require_authentication(api, name):
    from django.urls import reverse

    response = api.get(reverse(name))
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "not_authenticated"


def test_unknown_route_uses_error_format(api):
    response = api.get("/api/v1/nao-existe/")
    assert response.status_code == 404
    assert response.json()["error"]["code"] == "not_found"


def test_openapi_schema_is_generated(api):
    from django.urls import reverse

    response = api.get(reverse("schema"))
    assert response.status_code == 200
    content = response.content.decode()
    for path in ("/api/v1/auth/login/", "/api/v1/workouts/", "/api/v1/progress/history/"):
        assert path in content


def test_cors_rejects_unlisted_origin(api, settings):
    from django.urls import reverse

    settings.CORS_ALLOWED_ORIGINS = ["https://app.example.com"]
    allowed = api.get(reverse("health"), HTTP_ORIGIN="https://app.example.com")
    denied = api.get(reverse("health"), HTTP_ORIGIN="https://outro.example.com")
    assert allowed.headers["Access-Control-Allow-Origin"] == "https://app.example.com"
    assert "Access-Control-Allow-Origin" not in denied.headers
