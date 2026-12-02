"""Regras de escrita de contas, tokens, senhas e consentimentos."""

import logging
import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.hashers import check_password, make_password
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.core.mail import send_mail
from django.db import IntegrityError, transaction
from django.utils import timezone
from rest_framework.exceptions import ValidationError
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.settings import api_settings as jwt_settings
from rest_framework_simplejwt.token_blacklist.models import BlacklistedToken, OutstandingToken
from rest_framework_simplejwt.tokens import RefreshToken

from apps.core.exceptions import AppError, ConflictError

from .models import Consent, User
from .signals import consent_revoked

logger = logging.getLogger(__name__)

REVOCABLE_CONSENTS = {Consent.Kind.HEALTH_DATA, Consent.Kind.AI_PROCESSING}


# --- Tokens ---------------------------------------------------------------


def issue_tokens(user: User) -> dict[str, str]:
    refresh = RefreshToken.for_user(user)
    return {"access": str(refresh.access_token), "refresh": str(refresh)}


def blacklist_user_tokens(user: User) -> None:
    for token in OutstandingToken.objects.filter(user=user):
        BlacklistedToken.objects.get_or_create(token=token)


def logout(user: User, raw_refresh: str) -> None:
    try:
        token = RefreshToken(raw_refresh)
    except TokenError:
        return  # Já expirado ou invalidado: o objetivo do logout está cumprido.
    if str(token.get(jwt_settings.USER_ID_CLAIM)) != str(user.pk):
        raise AppError("O token não pertence a esta conta.", code="invalid_token")
    token.blacklist()


# --- Conta ----------------------------------------------------------------


def _require_password(user: User, password: str | None) -> None:
    if not password or not user.check_password(password):
        raise AppError("Senha atual incorreta.", code="invalid_password")


def register_user(*, name, username, email, password, birth_date) -> User:
    try:
        with transaction.atomic():
            user = User.objects.create_user(
                email=email,
                username=username,
                name=name,
                password=password,
                birth_date=birth_date,
            )
            for kind in (Consent.Kind.TERMS, Consent.Kind.PRIVACY):
                Consent.objects.create(
                    user=user, kind=kind, version=settings.LEGAL_DOCUMENTS_VERSION
                )
    except IntegrityError as exc:
        raise ConflictError(
            "E-mail ou nome de usuário já cadastrado.", code="account_exists"
        ) from exc
    return user


def update_account(user: User, data: dict) -> User:
    data = dict(data)
    current_password = data.pop("current_password", None)
    if "email" in data and data["email"] != user.email:
        _require_password(user, current_password)
    for field, value in data.items():
        setattr(user, field, value)
    try:
        with transaction.atomic():
            user.save()
    except IntegrityError as exc:
        raise ConflictError(
            "E-mail ou nome de usuário já cadastrado.", code="account_exists"
        ) from exc
    return user


def delete_account(user: User, password: str) -> None:
    """Exclusão definitiva da conta e de todos os dados ligados a ela."""
    _require_password(user, password)
    with transaction.atomic():
        blacklist_user_tokens(user)
        user.delete()


# --- Senha ----------------------------------------------------------------


def _validate_new_password(password: str, user: User) -> None:
    try:
        validate_password(password, user=user)
    except DjangoValidationError as exc:
        raise ValidationError({"new_password": exc.messages}) from exc


def change_password(user: User, current_password: str, new_password: str) -> dict:
    _require_password(user, current_password)
    _validate_new_password(new_password, user)
    with transaction.atomic():
        user.set_password(new_password)
        user.save(update_fields=["password"])
        blacklist_user_tokens(user)
    return issue_tokens(user)


def request_password_reset(email: str) -> None:
    """Envia um código. Não revela se o e-mail existe."""
    user = User.objects.filter(email=email.strip().lower(), is_active=True).first()
    if user is None:
        return
    now = timezone.now()
    with transaction.atomic():
        User.objects.select_for_update().get(pk=user.pk)
        resend_limit = now - timedelta(seconds=settings.PASSWORD_RESET_RESEND_SECONDS)
        if user.reset_codes.filter(created_at__gt=resend_limit).exists():
            return
        user.reset_codes.filter(used_at__isnull=True).update(used_at=now)
        code = f"{secrets.randbelow(1_000_000):06d}"
        user.reset_codes.create(
            code_hash=make_password(code),
            expires_at=now + timedelta(minutes=settings.PASSWORD_RESET_CODE_MINUTES),
        )
    try:
        send_mail(
            "FitCoach: código para redefinir a senha",
            f"Seu código é {code}. Ele vale por "
            f"{settings.PASSWORD_RESET_CODE_MINUTES} minutos.\n\n"
            "Se você não pediu a redefinição, ignore esta mensagem.",
            settings.DEFAULT_FROM_EMAIL,
            [user.email],
        )
    except Exception as exc:  # A resposta pública não pode mudar por falha de envio.
        logger.error("Falha ao enviar e-mail de recuperação: %s", type(exc).__name__)


def confirm_password_reset(email: str, code: str, new_password: str) -> None:
    invalid = AppError("Código inválido ou expirado.", code="invalid_reset_code")
    user = User.objects.filter(email=email.strip().lower(), is_active=True).first()
    if user is None:
        raise invalid

    # A tentativa errada precisa ser gravada, por isso o erro é lançado fora da transação.
    matched_id = None
    with transaction.atomic():
        reset = (
            user.reset_codes.select_for_update()
            .filter(used_at__isnull=True, expires_at__gt=timezone.now())
            .order_by("-created_at")
            .first()
        )
        if reset and reset.attempts < settings.PASSWORD_RESET_MAX_ATTEMPTS:
            if check_password(code, reset.code_hash):
                matched_id = reset.pk
            else:
                reset.attempts += 1
                reset.save(update_fields=["attempts"])
    if matched_id is None:
        raise invalid

    _validate_new_password(new_password, user)
    with transaction.atomic():
        consumed = user.reset_codes.filter(pk=matched_id, used_at__isnull=True).update(
            used_at=timezone.now()
        )
        if not consumed:
            raise invalid
        user.set_password(new_password)
        user.save(update_fields=["password"])
        blacklist_user_tokens(user)


# --- Consentimentos ---------------------------------------------------------


def has_consent(user: User, kind: str) -> bool:
    return Consent.objects.filter(user=user, kind=kind, revoked_at__isnull=True).exists()


def consent_status(user: User) -> list[dict]:
    active = {c.kind: c for c in Consent.objects.filter(user=user, revoked_at__isnull=True)}
    result = []
    for kind in Consent.Kind.values:
        consent = active.get(kind)
        result.append(
            {
                "kind": kind,
                "granted": consent is not None,
                "version": consent.version if consent else None,
                "granted_at": consent.granted_at if consent else None,
            }
        )
    return result


def set_consent(user: User, kind: str, granted: bool) -> None:
    if not granted and kind not in REVOCABLE_CONSENTS:
        raise AppError(
            "Os termos e a política só deixam de valer com a exclusão da conta.",
            code="consent_not_revocable",
        )
    with transaction.atomic():
        User.objects.select_for_update().get(pk=user.pk)
        active = Consent.objects.filter(user=user, kind=kind, revoked_at__isnull=True).first()
        if granted:
            if active and active.version == settings.LEGAL_DOCUMENTS_VERSION:
                return
            if active:
                active.revoked_at = timezone.now()
                active.save(update_fields=["revoked_at"])
            Consent.objects.create(user=user, kind=kind, version=settings.LEGAL_DOCUMENTS_VERSION)
        elif active:
            active.revoked_at = timezone.now()
            active.save(update_fields=["revoked_at"])
            consent_revoked.send(sender=Consent, user=user, kind=kind)
