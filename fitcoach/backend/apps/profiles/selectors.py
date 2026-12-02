from .models import Profile


def get_profile(user) -> Profile:
    """O perfil é criado no primeiro acesso."""
    profile, _ = Profile.objects.get_or_create(user=user)
    return profile
