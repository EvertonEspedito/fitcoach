import logging

import pytest

from apps.core.log_filters import RedactSecretsFilter, redact


@pytest.mark.parametrize(
    "text",
    [
        "Authorization: Bearer abc.def.segredo123",
        'corpo {"password": "segredo123"}',
        "refresh=segredo123&x=1",
        "api_key: segredo123",
    ],
)
def test_redact_hides_secrets(text):
    cleaned = redact(text)
    assert "segredo123" not in cleaned
    assert "[oculto]" in cleaned


def test_redact_keeps_ordinary_text():
    text = "GET /api/v1/exercises/ 200"
    assert redact(text) == text


def test_filter_rewrites_record_with_arguments():
    record = logging.LogRecord("x", logging.INFO, __file__, 1, "token=%s", ("segredo123",), None)
    assert RedactSecretsFilter().filter(record) is True
    assert "segredo123" not in record.getMessage()
