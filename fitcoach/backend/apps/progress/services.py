from datetime import timedelta

from django.db import IntegrityError, transaction
from rest_framework.exceptions import ValidationError

from apps.core.dates import local_today
from apps.core.services import check_version, get_owned, id_conflict

from .models import BodyMeasurement


def _check_date(measured_on) -> None:
    # Um dia de folga cobre usuários em fusos à frente do padrão.
    if measured_on > local_today() + timedelta(days=1):
        raise ValidationError({"measured_on": "A data não pode estar no futuro."})


def create_measurement(user, data: dict) -> BodyMeasurement:
    data = dict(data)
    data.setdefault("measured_on", local_today())
    _check_date(data["measured_on"])
    try:
        with transaction.atomic():
            return BodyMeasurement.objects.create(user=user, **data)
    except IntegrityError as exc:
        raise id_conflict() from exc


def set_weight_for_date(user, measured_on, weight_kg) -> BodyMeasurement:
    """Usado pelo perfil: salvar várias vezes no mesmo dia não duplica a medida."""
    existing = (
        BodyMeasurement.objects.alive()
        .filter(user=user, measured_on=measured_on)
        .order_by("-created_at")
        .first()
    )
    if existing is None:
        return create_measurement(user, {"measured_on": measured_on, "weight_kg": weight_kg})
    if existing.weight_kg != weight_kg:
        existing.weight_kg = weight_kg
        existing.bump_and_save()
    return existing


def update_measurement(user, pk, data: dict) -> BodyMeasurement:
    data = dict(data)
    version = data.pop("version")
    if "measured_on" in data:
        _check_date(data["measured_on"])
    with transaction.atomic():
        measurement = get_owned(BodyMeasurement, user, pk, lock=True)
        check_version(measurement, version)
        for field, value in data.items():
            setattr(measurement, field, value)
        measurement.bump_and_save()
    return measurement


def delete_measurement(user, pk, version=None) -> None:
    with transaction.atomic():
        measurement = get_owned(BodyMeasurement, user, pk, lock=True)
        check_version(measurement, version)
        measurement.soft_delete()
