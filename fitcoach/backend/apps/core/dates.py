"""Datas no fuso do usuário."""

from datetime import date, datetime
from zoneinfo import ZoneInfo

from django.conf import settings
from django.utils import timezone


def to_local_date(moment: datetime) -> date:
    return timezone.localtime(moment, ZoneInfo(settings.DEFAULT_USER_TIME_ZONE)).date()


def local_today() -> date:
    return to_local_date(timezone.now())
