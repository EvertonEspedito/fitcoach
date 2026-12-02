"""Modelo base dos registros que o aplicativo sincroniza."""

import uuid

from django.db import models
from django.utils import timezone


class SyncQuerySet(models.QuerySet):
    def alive(self):
        return self.filter(deleted_at__isnull=True)


class SyncModel(models.Model):
    """UUID gerado também pelo app, versão para conflitos e exclusão lógica."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    version = models.PositiveIntegerField(default=1)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)
    deleted_at = models.DateTimeField(null=True, blank=True)

    objects = SyncQuerySet.as_manager()

    class Meta:
        abstract = True

    def bump_and_save(self) -> None:
        """Salva uma alteração incrementando a versão."""
        self.version += 1
        self.save()

    def soft_delete(self) -> None:
        self.deleted_at = timezone.now()
        self.bump_and_save()
