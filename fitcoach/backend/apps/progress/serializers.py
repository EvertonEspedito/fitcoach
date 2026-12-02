from datetime import timedelta
from decimal import Decimal

from rest_framework import serializers

from apps.core.dates import local_today

from .models import BodyMeasurement

DEFAULT_HISTORY_DAYS = 84  # 12 semanas
MAX_HISTORY_DAYS = 731


def weight_field(**kwargs) -> serializers.DecimalField:
    return serializers.DecimalField(
        max_digits=5,
        decimal_places=2,
        min_value=Decimal("20"),
        max_value=Decimal("400"),
        **kwargs,
    )


class MeasurementInputSerializer(serializers.Serializer):
    id = serializers.UUIDField(required=False)
    measured_on = serializers.DateField(required=False)
    weight_kg = weight_field()


class MeasurementUpdateSerializer(serializers.Serializer):
    version = serializers.IntegerField(min_value=1)
    measured_on = serializers.DateField(required=False)
    weight_kg = weight_field(required=False)


class MeasurementSerializer(serializers.ModelSerializer):
    class Meta:
        model = BodyMeasurement
        fields = ["id", "measured_on", "weight_kg", "version", "created_at", "updated_at"]


class MeasurementVersionSerializer(serializers.Serializer):
    version = serializers.IntegerField(min_value=1, required=False)


class DashboardQuerySerializer(serializers.Serializer):
    today = serializers.DateField(required=False, help_text="Data atual no calendário do usuário.")


class HistoryQuerySerializer(serializers.Serializer):
    exercise_id = serializers.UUIDField(required=False)
    compare = serializers.BooleanField(required=False)

    def get_fields(self):
        fields = super().get_fields()
        fields["from"] = serializers.DateField(required=False)
        fields["to"] = serializers.DateField(required=False)
        return fields

    def validate(self, attrs):
        end = attrs.get("to") or local_today()
        start = attrs.get("from")
        # Confere os anos antes das contas: datas extremas estourariam o cálculo.
        if any(day and not 2000 <= day.year <= 2100 for day in (start, end)):
            raise serializers.ValidationError("Período fora do intervalo aceito.")
        start = start or end - timedelta(days=DEFAULT_HISTORY_DAYS - 1)
        if start > end:
            raise serializers.ValidationError("A data inicial deve ser anterior à final.")
        if (end - start).days >= MAX_HISTORY_DAYS:
            raise serializers.ValidationError("O período máximo é de dois anos.")
        attrs["from"], attrs["to"] = start, end
        return attrs
