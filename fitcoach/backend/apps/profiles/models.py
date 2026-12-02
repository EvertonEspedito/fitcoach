from django.conf import settings
from django.db import models

from apps.core.models import SyncModel


class Profile(SyncModel):
    class Goal(models.TextChoices):
        HYPERTROPHY = "hypertrophy", "Hipertrofia"
        WEIGHT_LOSS = "weight_loss", "Emagrecimento"
        STRENGTH = "strength", "Ganho de força"
        CONDITIONING = "conditioning", "Condicionamento físico"
        HEALTH = "health", "Saúde e bem-estar"
        MAINTENANCE = "maintenance", "Manutenção física"

    class Experience(models.TextChoices):
        BEGINNER = "beginner", "Iniciante"
        INTERMEDIATE = "intermediate", "Intermediário"
        ADVANCED = "advanced", "Avançado"

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="profile"
    )
    height_cm = models.PositiveSmallIntegerField(null=True, blank=True)
    goal = models.CharField(max_length=20, choices=Goal.choices, blank=True)
    experience = models.CharField(max_length=20, choices=Experience.choices, blank=True)
    days_per_week = models.PositiveSmallIntegerField(null=True, blank=True)
    session_minutes = models.PositiveSmallIntegerField(null=True, blank=True)
    equipment = models.ManyToManyField("exercises.Equipment", blank=True)
    # Dado de saúde: só é gravado com consentimento específico.
    limitations = models.TextField(blank=True)
    preferences = models.TextField(blank=True)
    onboarding_completed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        verbose_name = "perfil"
        verbose_name_plural = "perfis"
