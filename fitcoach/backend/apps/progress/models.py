from django.conf import settings
from django.db import models

from apps.core.models import SyncModel


class BodyMeasurement(SyncModel):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="measurements"
    )
    measured_on = models.DateField()
    weight_kg = models.DecimalField(max_digits=5, decimal_places=2)

    class Meta:
        ordering = ["measured_on", "created_at"]
        indexes = [models.Index(fields=["user", "measured_on"])]
        verbose_name = "medida corporal"
        verbose_name_plural = "medidas corporais"
