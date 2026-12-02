"""Fixtures compartilhadas.

Os imports do Django ficam dentro das funções para que os testes de lógica pura
possam rodar mesmo sem o Django instalado.
"""

from datetime import date

import pytest

PASSWORD = "Treino-Forte-2026"
ADULT_BIRTH_DATE = date(1995, 5, 10)


@pytest.fixture(autouse=True)
def _clear_cache():
    """Zera os contadores de limite de requisições entre os testes."""
    try:
        from django.core.cache import cache
    except ImportError:
        yield
        return
    cache.clear()
    yield


@pytest.fixture
def api():
    from rest_framework.test import APIClient

    return APIClient()


@pytest.fixture
def make_user(db):
    from apps.accounts.services import register_user

    def factory(username="ana"):
        return register_user(
            name=username.title(),
            username=username,
            email=f"{username}@example.com",
            password=PASSWORD,
            birth_date=ADULT_BIRTH_DATE,
        )

    return factory


@pytest.fixture
def user(make_user):
    return make_user("ana")


@pytest.fixture
def other_user(make_user):
    return make_user("bruno")


@pytest.fixture
def client_for():
    """Cliente autenticado com um JWT verdadeiro."""
    from rest_framework.test import APIClient

    from apps.accounts.services import issue_tokens

    def factory(target):
        client = APIClient()
        client.credentials(HTTP_AUTHORIZATION=f"Bearer {issue_tokens(target)['access']}")
        return client

    return factory


@pytest.fixture
def auth(client_for, user):
    return client_for(user)


@pytest.fixture
def other_auth(client_for, other_user):
    return client_for(other_user)


@pytest.fixture
def catalog(db):
    from apps.exercises.catalog import load_catalog_file
    from apps.exercises.services import import_catalog

    return import_catalog(load_catalog_file())


@pytest.fixture
def exercise_id(catalog):
    """Devolve uma função que traduz o slug no ID do exercício."""
    from apps.exercises.catalog import exercise_uuid

    return lambda slug="supino-reto-barra": str(exercise_uuid(slug))
