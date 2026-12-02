from drf_spectacular.utils import extend_schema, inline_serializer
from rest_framework import serializers, status
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView
from rest_framework_simplejwt.views import TokenObtainPairView, TokenRefreshView

from . import services
from .serializers import (
    AccountDeleteSerializer,
    AccountUpdateSerializer,
    AuthResponseSerializer,
    ConsentStatusSerializer,
    ConsentUpdateSerializer,
    LoginSerializer,
    LogoutSerializer,
    PasswordChangeSerializer,
    PasswordResetConfirmSerializer,
    PasswordResetRequestSerializer,
    RefreshSerializer,
    RegisterSerializer,
    TokenPairSerializer,
    UserSerializer,
)

_MessageSerializer = inline_serializer("Message", {"message": serializers.CharField()})


def _validated(serializer_class, request, **kwargs) -> dict:
    serializer = serializer_class(data=request.data, **kwargs)
    serializer.is_valid(raise_exception=True)
    return serializer.validated_data


class _PublicView(APIView):
    authentication_classes: list = []
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]


class RegisterView(_PublicView):
    throttle_scope = "register"

    @extend_schema(request=RegisterSerializer, responses={201: AuthResponseSerializer})
    def post(self, request):
        data = dict(_validated(RegisterSerializer, request))
        data.pop("accept_terms")
        user = services.register_user(**data)
        body = {**services.issue_tokens(user), "user": UserSerializer(user).data}
        return Response(body, status=status.HTTP_201_CREATED)


class LoginView(TokenObtainPairView):
    serializer_class = LoginSerializer
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "login"


class RefreshView(TokenRefreshView):
    serializer_class = RefreshSerializer
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "refresh"


class LogoutView(APIView):
    @extend_schema(request=LogoutSerializer, responses={204: None})
    def post(self, request):
        data = _validated(LogoutSerializer, request)
        services.logout(request.user, data["refresh"])
        return Response(status=status.HTTP_204_NO_CONTENT)


class PasswordResetView(_PublicView):
    throttle_scope = "password_reset"

    @extend_schema(request=PasswordResetRequestSerializer, responses=_MessageSerializer)
    def post(self, request):
        data = _validated(PasswordResetRequestSerializer, request)
        services.request_password_reset(data["email"])
        return Response({"message": "Se o e-mail estiver cadastrado, enviaremos um código."})


class PasswordResetConfirmView(_PublicView):
    throttle_scope = "password_confirm"

    @extend_schema(request=PasswordResetConfirmSerializer, responses={204: None})
    def post(self, request):
        services.confirm_password_reset(**_validated(PasswordResetConfirmSerializer, request))
        return Response(status=status.HTTP_204_NO_CONTENT)


class PasswordChangeView(APIView):
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "sensitive"

    @extend_schema(request=PasswordChangeSerializer, responses=TokenPairSerializer)
    def post(self, request):
        data = _validated(PasswordChangeSerializer, request)
        return Response(services.change_password(request.user, **data))


class AccountView(APIView):
    throttle_scope = "sensitive"

    def get_throttles(self):
        if self.request.method in ("PATCH", "DELETE"):
            return [ScopedRateThrottle()]
        return []

    @extend_schema(responses=UserSerializer)
    def get(self, request):
        return Response(UserSerializer(request.user).data)

    @extend_schema(request=AccountUpdateSerializer, responses=UserSerializer)
    def patch(self, request):
        data = _validated(AccountUpdateSerializer, request, instance=request.user)
        user = services.update_account(request.user, data)
        return Response(UserSerializer(user).data)

    @extend_schema(request=AccountDeleteSerializer, responses={204: None})
    def delete(self, request):
        data = _validated(AccountDeleteSerializer, request)
        services.delete_account(request.user, data["password"])
        return Response(status=status.HTTP_204_NO_CONTENT)


class ConsentView(APIView):
    @extend_schema(responses=ConsentStatusSerializer(many=True))
    def get(self, request):
        data = services.consent_status(request.user)
        return Response(ConsentStatusSerializer(data, many=True).data)

    @extend_schema(request=ConsentUpdateSerializer, responses=ConsentStatusSerializer(many=True))
    def post(self, request):
        data = _validated(ConsentUpdateSerializer, request)
        services.set_consent(request.user, data["kind"], data["granted"])
        return self.get(request)
