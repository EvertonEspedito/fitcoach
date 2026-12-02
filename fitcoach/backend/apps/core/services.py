"""Regras compartilhadas pelos registros sincronizáveis."""

from django.shortcuts import get_object_or_404

from .exceptions import ConflictError


def get_owned(model, user, pk, *, lock: bool = False):
    """Busca um registro ativo do usuário. De outro usuário, responde 404."""
    queryset = model.objects.alive().filter(user=user)
    if lock:
        queryset = queryset.select_for_update()
    return get_object_or_404(queryset, pk=pk)


def check_version(instance, version: int | None) -> None:
    """Rejeita alterações feitas sobre uma versão antiga."""
    if version is not None and version != instance.version:
        raise ConflictError(
            "O registro foi alterado em outro lugar. Atualize antes de salvar.",
            code="version_conflict",
            details={"current_version": instance.version},
        )


def id_conflict() -> ConflictError:
    return ConflictError("Identificador já utilizado.", code="id_conflict")
