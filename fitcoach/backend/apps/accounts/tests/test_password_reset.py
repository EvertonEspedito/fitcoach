import re
from datetime import timedelta

import pytest
from django.urls import reverse
from django.utils import timezone

from apps.conftest import PASSWORD

pytestmark = pytest.mark.django_db

NEW_PASSWORD = "Nova-Senha-5527"


def request_code(api, mailoutbox, email="ana@example.com"):
    response = api.post(reverse("password-reset"), {"email": email})
    assert response.status_code == 200
    return re.search(r"\b(\d{6})\b", mailoutbox[-1].body).group(1)


def confirm(api, code, password=NEW_PASSWORD):
    return api.post(
        reverse("password-reset-confirm"),
        {"email": "ana@example.com", "code": code, "new_password": password},
    )


def wrong(code):
    return f"{(int(code) + 1) % 1_000_000:06d}"


def test_unknown_email_gets_same_answer_without_mail(api, user, mailoutbox):
    known = api.post(reverse("password-reset"), {"email": "ana@example.com"})
    unknown = api.post(reverse("password-reset"), {"email": "ninguem@example.com"})

    assert known.json() == unknown.json()
    assert len(mailoutbox) == 1


def test_code_is_stored_hashed(api, user, mailoutbox):
    code = request_code(api, mailoutbox)

    assert user.reset_codes.get().code_hash != code


def test_reset_changes_password_and_code_works_once(api, user, mailoutbox):
    code = request_code(api, mailoutbox)

    assert confirm(api, code).status_code == 204
    user.refresh_from_db()
    assert user.check_password(NEW_PASSWORD)
    assert not user.check_password(PASSWORD)
    assert confirm(api, code, "Mais-Uma-Senha-771").status_code == 400


def test_code_is_blocked_after_too_many_attempts(api, user, mailoutbox, settings):
    code = request_code(api, mailoutbox)

    for _ in range(settings.PASSWORD_RESET_MAX_ATTEMPTS):
        assert confirm(api, wrong(code)).status_code == 400
    response = confirm(api, code)

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "invalid_reset_code"


def test_expired_code_is_rejected(api, user, mailoutbox):
    code = request_code(api, mailoutbox)
    user.reset_codes.update(expires_at=timezone.now() - timedelta(seconds=1))

    assert confirm(api, code).status_code == 400


def test_weak_password_does_not_consume_code(api, user, mailoutbox):
    code = request_code(api, mailoutbox)

    assert confirm(api, code, "12345678").status_code == 400
    assert confirm(api, code).status_code == 204


def test_resend_is_limited(api, user, mailoutbox):
    api.post(reverse("password-reset"), {"email": "ana@example.com"})
    api.post(reverse("password-reset"), {"email": "ana@example.com"})

    assert len(mailoutbox) == 1
