from django.db import transaction
from django.utils import timezone

from apps.accounts.models import Consent
from apps.accounts.services import has_consent
from apps.core.dates import local_today
from apps.core.exceptions import AppError
from apps.core.services import check_version
from apps.progress.services import set_weight_for_date

from .models import Profile
from .selectors import get_profile


def _missing_onboarding_fields(profile: Profile) -> list[str]:
    user = profile.user
    required = {
        "birth_date": user.birth_date,
        "height_cm": profile.height_cm,
        "weight_kg": user.measurements.filter(deleted_at__isnull=True).exists(),
        "goal": profile.goal,
        "experience": profile.experience,
        "days_per_week": profile.days_per_week,
        "session_minutes": profile.session_minutes,
        "equipment": profile.equipment.exists(),
    }
    return [name for name, value in required.items() if not value]


def update_profile(user, data: dict) -> Profile:
    data = dict(data)
    version = data.pop("version")
    weight = data.pop("weight_kg", None)
    birth_date = data.pop("birth_date", None)
    equipment = data.pop("equipment", None)
    complete = data.pop("complete_onboarding", False)

    with transaction.atomic():
        profile = Profile.objects.select_for_update().get(pk=get_profile(user).pk)
        profile.user = user
        check_version(profile, version)

        if data.get("limitations") and not has_consent(user, Consent.Kind.HEALTH_DATA):
            raise AppError(
                "Autorize o uso de dados de saúde para registrar limitações.",
                code="consent_required",
                details={"kind": Consent.Kind.HEALTH_DATA.value},
            )

        for field, value in data.items():
            setattr(profile, field, value)
        if birth_date is not None:
            user.birth_date = birth_date
            user.save(update_fields=["birth_date"])
        if weight is not None:
            set_weight_for_date(user, local_today(), weight)
        if equipment is not None:
            profile.equipment.set(equipment)

        if complete:
            missing = _missing_onboarding_fields(profile)
            if missing:
                raise AppError(
                    "Preencha os dados obrigatórios para concluir a avaliação.",
                    code="onboarding_incomplete",
                    details={"missing_fields": missing},
                )
            profile.onboarding_completed_at = profile.onboarding_completed_at or timezone.now()

        profile.bump_and_save()
    return profile
