from django.contrib import admin

from .models import Equipment, Exercise, MuscleGroup


@admin.register(Exercise)
class ExerciseAdmin(admin.ModelAdmin):
    list_display = ("name", "primary_group", "difficulty", "is_active")
    list_filter = ("primary_group", "difficulty", "is_active")
    search_fields = ("name", "slug")
    filter_horizontal = ("secondary_groups", "equipment")
    prepopulated_fields = {"slug": ("name",)}


@admin.register(MuscleGroup)
class MuscleGroupAdmin(admin.ModelAdmin):
    list_display = ("name", "slug", "order")


@admin.register(Equipment)
class EquipmentAdmin(admin.ModelAdmin):
    list_display = ("name", "slug")
