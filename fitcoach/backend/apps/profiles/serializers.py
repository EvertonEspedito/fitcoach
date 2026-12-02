from decimal import Decimal

from django.core.exceptions import ValidationError as DjangoValidationError
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import extend_schema_field
from rest_framework import serializers

from apps.accounts.validators import validate_birth_date
from apps.exercises.models import Equipment
from apps.progress.selectors import latest_measurement

from .models import Profile


class ProfileSerializer(serializers.ModelSerializer):
    birth_date = serializers.DateField(source="user.birth_date", read_only=True)
    weight_kg = serializers.SerializerMethodField()
    equipment = serializers.SlugRelatedField(many=True, read_only=True, slug_field="slug")
    onboarding_completed = serializers.SerializerMethodField()

    class Meta:
        model = Profile
        fields = [
            "id",
            "birth_date",
            "height_cm",
            "weight_kg",
            "goal",
            "experience",
            "days_per_week",
            "session_minutes",
            "equipment",
            "limitations",
            "preferences",
            "onboarding_completed",
            "onboarding_completed_at",
            "version",
            "updated_at",
        ]
        read_only_fields = fields

    @extend_schema_field(OpenApiTypes.FLOAT)
    def get_weight_kg(self, profile):
        measurement = latest_measurement(profile.user)
        return float(measurement.weight_kg) if measurement else None

    @extend_schema_field(OpenApiTypes.BOOL)
    def get_onboarding_completed(self, profile):
        return profile.onboarding_completed_at is not None


class ProfileUpdateSerializer(serializers.Serializer):
    version = serializers.IntegerField(min_value=1)
    birth_date = serializers.DateField(required=False)
    height_cm = serializers.IntegerField(min_value=100, max_value=250, required=False)
    weight_kg = serializers.DecimalField(
        max_digits=5,
        decimal_places=2,
        min_value=Decimal("20"),
        max_value=Decimal("400"),
        required=False,
    )
    goal = serializers.ChoiceField(choices=Profile.Goal.choices, required=False)
    experience = serializers.ChoiceField(choices=Profile.Experience.choices, required=False)
    days_per_week = serializers.IntegerField(min_value=1, max_value=7, required=False)
    session_minutes = serializers.IntegerField(min_value=10, max_value=240, required=False)
    equipment = serializers.SlugRelatedField(
        many=True, slug_field="slug", queryset=Equipment.objects.all(), required=False
    )
    limitations = serializers.CharField(max_length=2000, allow_blank=True, required=False)
    preferences = serializers.CharField(max_length=2000, allow_blank=True, required=False)
    complete_onboarding = serializers.BooleanField(required=False)

    def validate_birth_date(self, value):
        try:
            validate_birth_date(value)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.messages) from exc
        return value
