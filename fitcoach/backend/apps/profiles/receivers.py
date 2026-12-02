from django.db.models import F
from django.dispatch import receiver
from django.utils import timezone

from apps.accounts.models import Consent
from apps.accounts.signals import consent_revoked

from .models import Profile


@receiver(consent_revoked, dispatch_uid="profiles_erase_health_data")
def erase_health_data(sender, user, kind, **kwargs):
    """Sem consentimento, as limitações físicas informadas são apagadas."""
    if kind != Consent.Kind.HEALTH_DATA:
        return
    Profile.objects.filter(user=user).exclude(limitations="").update(
        limitations="", version=F("version") + 1, updated_at=timezone.now()
    )
