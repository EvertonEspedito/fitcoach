from rest_framework import serializers

from .models import Equipment, Exercise, MuscleGroup


class ExerciseSerializer(serializers.ModelSerializer):
    primary_group = serializers.CharField(source="primary_group_id", read_only=True)
    secondary_groups = serializers.SlugRelatedField(many=True, read_only=True, slug_field="slug")
    equipment = serializers.SlugRelatedField(many=True, read_only=True, slug_field="slug")
    instructions = serializers.ListField(child=serializers.CharField(), read_only=True)

    class Meta:
        model = Exercise
        fields = [
            "id",
            "slug",
            "name",
            "description",
            "primary_group",
            "secondary_groups",
            "equipment",
            "difficulty",
            "measure_type",
            "instructions",
            "default_sets",
            "reps_min",
            "reps_max",
            "duration_seconds",
            "rest_seconds",
            "image_url",
            "media_license",
            "media_attribution",
            "is_active",
            "updated_at",
        ]
        read_only_fields = fields


class CategorySerializer(serializers.ModelSerializer):
    exercise_count = serializers.IntegerField(read_only=True)

    class Meta:
        model = MuscleGroup
        fields = ["slug", "name", "order", "exercise_count"]


class EquipmentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Equipment
        fields = ["slug", "name"]


class ExerciseFilterSerializer(serializers.Serializer):
    search = serializers.CharField(max_length=80, required=False, allow_blank=True)
    group = serializers.SlugField(required=False)
    include_secondary = serializers.BooleanField(required=False)
    equipment = serializers.SlugField(required=False)
    difficulty = serializers.ChoiceField(choices=Exercise.Difficulty.choices, required=False)
