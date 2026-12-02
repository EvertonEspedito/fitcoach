"""Remove segredos que porventura apareçam em mensagens de log."""

import logging
import re

_PATTERNS = (
    # Cabeçalho de autorização
    (re.compile(r"(?i)(bearer\s+)[A-Za-z0-9._\-]+"), r"\1[oculto]"),
    # Pares chave=valor ou "chave": "valor"
    (
        re.compile(
            r"""(?i)((?:password|senha|token|refresh|access|secret|api_key|code)"""
            r"""["']?\s*[:=]\s*["']?)[^\s"',&}]+"""
        ),
        r"\1[oculto]",
    ),
)


def redact(text: str) -> str:
    for pattern, replacement in _PATTERNS:
        text = pattern.sub(replacement, text)
    return text


class RedactSecretsFilter(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        message = record.getMessage()
        cleaned = redact(message)
        if cleaned != message:
            record.msg = cleaned
            record.args = ()
        return True
