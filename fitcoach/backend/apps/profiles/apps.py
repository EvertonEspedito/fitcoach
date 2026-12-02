from django.apps import AppConfig


class ProfilesConfig(AppConfig):
    name = "apps.profiles"
    verbose_name = "Perfis"

    def ready(self):
        from . import receivers  # noqa: F401  (registra os sinais)
