from django.db import transaction

from .catalog import CatalogError, exercise_uuid, validate_catalog
from .models import Equipment, Exercise, MuscleGroup


def import_catalog(data: dict) -> dict[str, int]:
    """Cria ou atualiza o catálogo. Pode ser repetido e nunca apaga exercícios."""
    errors = validate_catalog(data)
    if errors:
        raise CatalogError(errors)

    result = {"created": 0, "updated": 0, "unchanged": 0}
    with transaction.atomic():
        for order, group in enumerate(data["muscle_groups"]):
            MuscleGroup.objects.update_or_create(
                slug=group["slug"], defaults={"name": group["name"], "order": order}
            )
        for item in data["equipment"]:
            Equipment.objects.update_or_create(slug=item["slug"], defaults={"name": item["name"]})

        for item in data["exercises"]:
            result[_import_exercise(item)] += 1
    return result


def _import_exercise(item: dict) -> str:
    reps = item.get("reps") or [None, None]
    values = {
        "name": item["name"],
        "description": item["description"],
        "primary_group_id": item["group"],
        "difficulty": item["level"],
        "measure_type": item["type"],
        "instructions": item["steps"],
        "default_sets": item["sets"],
        "reps_min": reps[0],
        "reps_max": reps[1],
        "duration_seconds": item.get("seconds"),
        "rest_seconds": item["rest"],
    }
    exercise = Exercise.objects.filter(slug=item["slug"]).first()
    if exercise is None:
        exercise = Exercise.objects.create(
            id=exercise_uuid(item["slug"]), slug=item["slug"], **values
        )
        outcome = "created"
    else:
        changed = any(getattr(exercise, field) != value for field, value in values.items())
        changed = changed or (
            set(exercise.secondary_groups.values_list("slug", flat=True)) != set(item["secondary"])
        )
        changed = changed or (
            set(exercise.equipment.values_list("slug", flat=True)) != set(item["equipment"])
        )
        if not changed:
            return "unchanged"
        for field, value in values.items():
            setattr(exercise, field, value)
        exercise.save()
        outcome = "updated"
    exercise.secondary_groups.set(item["secondary"])
    exercise.equipment.set(item["equipment"])
    return outcome
