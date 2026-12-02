from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ObjectDoesNotExist
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers
from rest_framework_simplejwt.exceptions import InvalidToken
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer, TokenRefreshSerializer

from .models import Consent, User
from .validators import validate_birth_date, validate_username


def password_field(**kwargs) -> serializers.CharField:
    """Senha sem remover espaços e sem aparecer em respostas."""
    return serializers.CharField(write_only=True, trim_whitespace=False, max_length=128, **kwargs)


class _IdentityValidationMixin:
    """Normaliza e confere e-mail, nome de usuário e nascimento."""

    def _others(self):
        queryset = User.objects.all()
        if self.instance is not None:
            queryset = queryset.exclude(pk=self.instance.pk)
        return queryset

    def validate_email(self, value):
        value = value.strip().lower()
        if self._others().filter(email=value).exists():
            raise serializers.ValidationError("Este e-mail já está cadastrado.")
        return value

    def validate_username(self, value):
        value = value.strip().lower()
        try:
            validate_username(value)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.messages) from exc
        if self._others().filter(username=value).exists():
            raise serializers.ValidationError("Este nome de usuário já está em uso.")
        return value

    def validate_birth_date(self, value):
        try:
            validate_birth_date(value)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.messages) from exc
        return value


class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ["id", "name", "username", "email", "birth_date", "date_joined"]
        read_only_fields = fields


class AuthResponseSerializer(serializers.Serializer):
    access = serializers.CharField()
    refresh = serializers.CharField()
    user = UserSerializer()


class TokenPairSerializer(serializers.Serializer):
    access = serializers.CharField()
    refresh = serializers.CharField()


class RegisterSerializer(_IdentityValidationMixin, serializers.Serializer):
    name = serializers.CharField(max_length=120)
    username = serializers.CharField(max_length=30)
    email = serializers.EmailField(max_length=254)
    password = password_field()
    birth_date = serializers.DateField()
    accept_terms = serializers.BooleanField()

    def validate_accept_terms(self, value):
        if not value:
            raise serializers.ValidationError(
                "É preciso aceitar os termos e a política de privacidade."
            )
        return value

    def validate(self, attrs):
        candidate = User(email=attrs["email"], username=attrs["username"], name=attrs["name"])
        try:
            validate_password(attrs["password"], user=candidate)
        except DjangoValidationError as exc:
            raise serializers.ValidationError({"password": exc.messages}) from exc
        return attrs


class LoginSerializer(TokenObtainPairSerializer):
    default_error_messages = {"no_active_account": "E-mail ou senha incorretos."}

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.fields["password"].trim_whitespace = False

    def validate(self, attrs):
        attrs[self.username_field] = attrs[self.username_field].strip().lower()
        data = super().validate(attrs)
        data["user"] = UserSerializer(self.user).data
        return data


class RefreshSerializer(TokenRefreshSerializer):
    def validate(self, attrs):
        try:
            return super().validate(attrs)
        except ObjectDoesNotExist as exc:  # Conta excluída.
            raise InvalidToken("Sessão inválida. Entre novamente.") from exc


class LogoutSerializer(serializers.Serializer):
    refresh = serializers.CharField(write_only=True)


class PasswordResetRequestSerializer(serializers.Serializer):
    email = serializers.EmailField()


class PasswordResetConfirmSerializer(serializers.Serializer):
    email = serializers.EmailField()
    code = serializers.RegexField(r"^[0-9]{6}$", write_only=True)
    new_password = password_field()


class PasswordChangeSerializer(serializers.Serializer):
    current_password = password_field()
    new_password = password_field()


class AccountUpdateSerializer(_IdentityValidationMixin, serializers.Serializer):
    name = serializers.CharField(max_length=120, required=False)
    username = serializers.CharField(max_length=30, required=False)
    email = serializers.EmailField(max_length=254, required=False)
    birth_date = serializers.DateField(required=False)
    current_password = password_field(required=False)


class AccountDeleteSerializer(serializers.Serializer):
    password = password_field()


class ConsentStatusSerializer(serializers.Serializer):
    kind = serializers.ChoiceField(choices=Consent.Kind.choices)
    granted = serializers.BooleanField()
    version = serializers.CharField(allow_null=True)
    granted_at = serializers.DateTimeField(allow_null=True)


class ConsentUpdateSerializer(serializers.Serializer):
    kind = serializers.ChoiceField(choices=Consent.Kind.choices)
    granted = serializers.BooleanField()
