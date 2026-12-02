"""Desenvolvimento local. Nunca usar em produção."""

from .base import *  # noqa: F403
from .base import ALLOWED_HOSTS, SECRET_KEY, SPECTACULAR_SETTINGS

DEBUG = True

if not SECRET_KEY:
    SECRET_KEY = "somente-desenvolvimento-insegura-troque-em-producao-0123456789"

if not ALLOWED_HOSTS:
    # 10.0.2.2 é o computador visto de dentro do emulador Android.
    ALLOWED_HOSTS = ["localhost", "127.0.0.1", "10.0.2.2"]

EMAIL_BACKEND = "django.core.mail.backends.console.EmailBackend"

SPECTACULAR_SETTINGS = {
    **SPECTACULAR_SETTINGS,
    "SERVE_PERMISSIONS": ["rest_framework.permissions.AllowAny"],
}
