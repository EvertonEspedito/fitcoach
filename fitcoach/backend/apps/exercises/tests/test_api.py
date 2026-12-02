import copy
from io import StringIO

import pytest
from django.core.management import call_command
from django.urls import reverse

from apps.exercises.catalog import CatalogError, load_catalog_file
from apps.exercises.models import Exercise
from apps.exercises.services import import_catalog

pytestmark = pytest.mark.django_db


def listing(client, **params):
    response = client.get(reverse("exercise-list"), params)
    assert response.status_code == 200, response.json()
    return response.json()


def test_import_is_idempotent(catalog):
    again = import_catalog(load_catalog_file())

    assert catalog == {"created": 100, "updated": 0, "unchanged": 0}
    assert again == {"created": 0, "updated": 0, "unchanged": 100}


def test_import_updates_changed_exercise(catalog):
    data = copy.deepcopy(load_catalog_file())
    data["exercises"][0]["name"] = "Nome revisado"

    assert import_catalog(data)["updated"] == 1


def test_invalid_catalog_changes_nothing():
    data = copy.deepcopy(load_catalog_file())
    data["exercises"][0]["level"] = "impossivel"

    with pytest.raises(CatalogError):
        import_catalog(data)
    assert Exercise.objects.count() == 0


def test_load_catalog_command():
    output = StringIO()

    call_command("load_catalog", stdout=output)

    assert "Criados: 100" in output.getvalue()


def test_list_is_paginated(auth, catalog):
    body = listing(auth)

    assert body["count"] == 100
    assert len(body["results"]) == 20
    assert body["next"]


def test_search_ignores_accents(auth, catalog):
    plain = listing(auth, search="gluteos")["count"]
    accented = listing(auth, search="GLÚTEOS")["count"]

    assert plain == accented > 0


def test_search_finds_by_name(auth, catalog):
    names = [item["name"] for item in listing(auth, search="supino barra")["results"]]

    assert "Supino reto com barra" in names


def test_filter_by_group(auth, catalog):
    primary = listing(auth, group="peitoral")
    wider = listing(auth, group="triceps", include_secondary="true")

    assert primary["count"] == 10
    assert wider["count"] > 10


def test_filter_by_equipment_and_difficulty(auth, catalog):
    results = listing(auth, equipment="halteres", difficulty="beginner")["results"]

    assert results
    assert all("halteres" in item["equipment"] for item in results)
    assert all(item["difficulty"] == "beginner" for item in results)


def test_invalid_filter_is_rejected(auth):
    response = auth.get(reverse("exercise-list"), {"difficulty": "x"})

    assert response.status_code == 400


def test_categories_and_equipment(auth, catalog):
    categories = auth.get(reverse("exercise-categories")).json()
    equipment = auth.get(reverse("exercise-equipment")).json()

    assert len(categories) == 10
    assert all(item["exercise_count"] == 10 for item in categories)
    assert len(equipment) == 16


def test_inactive_exercise_leaves_list_but_keeps_detail(auth, exercise_id):
    pk = exercise_id()
    Exercise.objects.filter(pk=pk).update(is_active=False)

    assert listing(auth)["count"] == 99
    detail = auth.get(reverse("exercise-detail", args=[pk]))
    assert detail.status_code == 200
    assert detail.json()["instructions"]
