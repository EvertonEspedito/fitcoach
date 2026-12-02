from django.contrib.auth.base_user import BaseUserManager


class UserManager(BaseUserManager):
    use_in_migrations = True

    def create_user(self, email, username, name, password=None, **extra):
        if not email or not username or not name:
            raise ValueError("E-mail, nome de usuário e nome são obrigatórios.")
        user = self.model(email=email, username=username, name=name, **extra)
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email, username, name, password=None, **extra):
        extra.setdefault("is_staff", True)
        extra.setdefault("is_superuser", True)
        if not extra["is_staff"] or not extra["is_superuser"]:
            raise ValueError("Superusuário precisa de is_staff e is_superuser.")
        return self.create_user(email, username, name, password, **extra)

    def get_by_natural_key(self, email):
        return self.get(email__iexact=email)
