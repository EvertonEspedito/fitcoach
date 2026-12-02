from django.urls import path

from . import views

urlpatterns = [
    path("workouts/", views.WorkoutListView.as_view(), name="workout-list"),
    path("workouts/<uuid:pk>/", views.WorkoutDetailView.as_view(), name="workout-detail"),
    path("plans/", views.PlanListView.as_view(), name="plan-list"),
    path("plans/<uuid:pk>/", views.PlanDetailView.as_view(), name="plan-detail"),
    path("sessions/", views.SessionListView.as_view(), name="session-list"),
    path("sessions/<uuid:pk>/", views.SessionDetailView.as_view(), name="session-detail"),
]
