"""Leitura e validação do catálogo inicial. Não depende do Django."""

import json
import unicodedata
import uuid
from pathlib import Path

CATALOG_PATH = Path(__file__).resolve().parent / "data" / "catalog.json"
CATALOG_NAMESPACE = uuid.uuid5(uuid.NAMESPACE_URL, "https://fitcoach.app/catalog")
LEVELS = {"beginner", "intermediate", "advanced"}
MEASURE_TYPES = {"reps", "time"}


class CatalogError(ValueError):
    def __init__(self, errors: list[str]):
        self.errors = errors
        super().__init__("Catálogo inválido:\n" + "\n".join(errors))


def exercise_uuid(slug: str) -> uuid.UUID:
    """Mesmo ID em todos os ambientes, o que facilita a sincronização."""
    return uuid.uuid5(CATALOG_NAMESPACE, slug)


def normalize_text(value: str) -> str:
    """Minúsculas e sem acentos, para pesquisa."""
    decomposed = unicodedata.normalize("NFKD", value)
    plain = "".join(c for c in decomposed if not unicodedata.combining(c))
    return " ".join(plain.casefold().split())


def load_catalog_file(path: Path = CATALOG_PATH) -> dict:
    with path.open(encoding="utf-8") as handle:
        return json.load(handle)


def _duplicates(values: list[str]) -> set[str]:
    seen: set[str] = set()
    repeated: set[str] = set()
    for value in values:
        (repeated if value in seen else seen).add(value)
    return repeated


def validate_catalog(data: dict) -> list[str]:
    """Devolve a lista de problemas encontrados. Lista vazia significa válido."""
    errors: list[str] = []
    groups = [g["slug"] for g in data.get("muscle_groups", [])]
    equipment = [e["slug"] for e in data.get("equipment", [])]
    exercises = data.get("exercises", [])

    for label, values in (
        ("grupo", groups),
        ("equipamento", equipment),
        ("exercício", [e.get("slug", "") for e in exercises]),
        ("nome", [normalize_text(e.get("name", "")) for e in exercises]),
    ):
        errors.extend(f"{label} repetido: {value}" for value in sorted(_duplicates(values)))

    required = {
        "slug",
        "name",
        "group",
        "secondary",
        "equipment",
        "level",
        "type",
        "sets",
        "rest",
        "description",
        "steps",
    }
    for item in exercises:
        slug = item.get("slug", "?")
        missing = required - item.keys()
        if missing:
            errors.append(f"{slug}: campos ausentes {sorted(missing)}")
            continue
        if item["group"] not in groups:
            errors.append(f"{slug}: grupo desconhecido {item['group']}")
        if any(g not in groups for g in item["secondary"]) or item["group"] in item["secondary"]:
            errors.append(f"{slug}: grupos secundários inválidos")
        if not item["equipment"] or any(e not in equipment for e in item["equipment"]):
            errors.append(f"{slug}: equipamentos inválidos")
        if item["level"] not in LEVELS:
            errors.append(f"{slug}: nível inválido")
        if item["type"] not in MEASURE_TYPES:
            errors.append(f"{slug}: tipo inválido")
        elif item["type"] == "reps":
            reps = item.get("reps")
            if (
                not reps
                or len(reps) != 2
                or not 1 <= reps[0] <= reps[1] <= 100
                or "seconds" in item
            ):
                errors.append(f"{slug}: repetições inválidas")
        else:
            seconds = item.get("seconds")
            if not seconds or not 5 <= seconds <= 7200 or "reps" in item:
                errors.append(f"{slug}: duração inválida")
        if not 1 <= item["sets"] <= 10:
            errors.append(f"{slug}: séries inválidas")
        if not 0 <= item["rest"] <= 600:
            errors.append(f"{slug}: descanso inválido")
        if len(item["description"]) < 20:
            errors.append(f"{slug}: descrição curta demais")
        if len(item["steps"]) < 2 or any(not step.strip() for step in item["steps"]):
            errors.append(f"{slug}: instruções insuficientes")
    return errors
