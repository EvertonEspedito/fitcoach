"""Valida o arquivo do catálogo. Não depende do Django."""

import copy
from collections import Counter

from apps.exercises.catalog import (
    exercise_uuid,
    load_catalog_file,
    normalize_text,
    validate_catalog,
)


def test_catalog_is_valid():
    assert validate_catalog(load_catalog_file()) == []


def test_catalog_covers_every_group():
    data = load_catalog_file()
    counts = Counter(item["group"] for item in data["exercises"])

    assert len(data["muscle_groups"]) == 10
    assert len(data["exercises"]) == 100
    assert set(counts.values()) == {10}


def test_catalog_publishes_no_media_without_license():
    for item in load_catalog_file()["exercises"]:
        assert not item.get("image_url")


def test_exercise_id_is_stable_and_unique():
    assert exercise_uuid("prancha") == exercise_uuid("prancha")
    assert exercise_uuid("prancha") != exercise_uuid("prancha-lateral")


def test_normalize_text_removes_accents():
    assert normalize_text("  Bíceps   MÁQUINA ") == "biceps maquina"


def test_validator_reports_problems():
    data = copy.deepcopy(load_catalog_file())
    data["exercises"][0]["group"] = "inexistente"
    data["exercises"][1]["reps"] = [12, 8]
    data["exercises"].append(data["exercises"][2])

    errors = "\n".join(validate_catalog(data))

    assert "grupo desconhecido" in errors
    assert "repetições inválidas" in errors
    assert "exercício repetido" in errors
