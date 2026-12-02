from django.urls import path

from . import views

urlpatterns = [
    path("exercises/", views.ExerciseListView.as_view(), name="exercise-list"),
    path("exercises/categories/", views.CategoryListView.as_view(), name="exercise-categories"),
    path("exercises/equipment/", views.EquipmentListView.as_view(), name="exercise-equipment"),
    path("exercises/<uuid:pk>/", views.ExerciseDetailView.as_view(), name="exercise-detail"),
]
