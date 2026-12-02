import uuid

from django.db import models

from .catalog import normalize_text


class MuscleGroup(models.Model):
    slug = models.SlugField(primary_key=True, max_length=40)
    name = models.CharField("nome", max_length=60)
    order = models.PositiveSmallIntegerField("ordem", default=0)

    class Meta:
        ordering = ["order", "name"]
        verbose_name = "grupo muscular"
        verbose_name_plural = "grupos musculares"

    def __str__(self) -> str:
        return self.name


class Equipment(models.Model):
    slug = models.SlugField(primary_key=True, max_length=40)
    name = models.CharField("nome", max_length=60)

    class Meta:
        ordering = ["name"]
        verbose_name = "equipamento"

    def __str__(self) -> str:
        return self.name


class Exercise(models.Model):
    class Difficulty(models.TextChoices):
        BEGINNER = "beginner", "Iniciante"
        INTERMEDIATE = "intermediate", "Intermediário"
        ADVANCED = "advanced", "Avançado"

    class MeasureType(models.TextChoices):
        REPS = "reps", "Repetições"
        TIME = "time", "Tempo"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    slug = models.SlugField(unique=True, max_length=80)
    name = models.CharField("nome", max_length=100)
    description = models.TextField("descrição")
    primary_group = models.ForeignKey(
        MuscleGroup, on_delete=models.PROTECT, related_name="primary_exercises"
    )
    secondary_groups = models.ManyToManyField(
        MuscleGroup, blank=True, related_name="secondary_exercises"
    )
    # Todos os equipamentos listados são necessários.
    equipment = models.ManyToManyField(Equipment, related_name="exercises")
    difficulty = models.CharField(max_length=20, choices=Difficulty.choices)
    measure_type = models.CharField(
        max_length=10, choices=MeasureType.choices, default=MeasureType.REPS
    )
    instructions = models.JSONField("instruções", default=list)
    default_sets = models.PositiveSmallIntegerField(default=3)
    reps_min = models.PositiveSmallIntegerField(null=True, blank=True)
    reps_max = models.PositiveSmallIntegerField(null=True, blank=True)
    duration_seconds = models.PositiveIntegerField(null=True, blank=True)
    rest_seconds = models.PositiveSmallIntegerField(default=60)
    # Mídia somente com direito de uso registrado.
    image_url = models.URLField(blank=True)
    media_license = models.CharField(max_length=100, blank=True)
    media_attribution = models.CharField(max_length=200, blank=True)
    search_text = models.TextField(editable=False, blank=True)
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        verbose_name = "exercício"

    def __str__(self) -> str:
        return self.name

    def save(self, *args, **kwargs):
        self.search_text = normalize_text(f"{self.name} {self.description}")
        super().save(*args, **kwargs)

    def clean(self):
        from django.core.exceptions import ValidationError

        if self.image_url and not self.media_license:
            raise ValidationError(
                {"media_license": "Informe a licença antes de publicar uma imagem."}
            )
