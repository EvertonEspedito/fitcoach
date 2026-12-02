import re
from datetime import date

from django.conf import settings
from django.core.exceptions import ValidationError

from apps.core.dates import local_today

USERNAME_PATTERN = re.compile(r"[a-z0-9_.]{3,30}")
MAXIMUM_AGE = 100


def age_on(birth_date: date, today: date) -> int:
    had_birthday = (today.month, today.day) >= (birth_date.month, birth_date.day)
    return today.year - birth_date.year - (0 if had_birthday else 1)


def validate_username(value: str) -> None:
    if not USERNAME_PATTERN.fullmatch(value):
        raise ValidationError("Use de 3 a 30 caracteres: letras sem acento, números, ponto ou _.")


def validate_birth_date(value: date) -> None:
    today = local_today()
    if value > today:
        raise ValidationError("A data de nascimento não pode estar no futuro.")
    age = age_on(value, today)
    if age < settings.MINIMUM_AGE:
        raise ValidationError(f"É preciso ter pelo menos {settings.MINIMUM_AGE} anos.")
    if age > MAXIMUM_AGE:
        raise ValidationError("Confira a data de nascimento.")
