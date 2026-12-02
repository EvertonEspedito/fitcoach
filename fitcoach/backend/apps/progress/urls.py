from django.urls import path

from . import views

urlpatterns = [
    path("progress/", views.ProgressView.as_view(), name="progress"),
    path("progress/history/", views.HistoryView.as_view(), name="progress-history"),
    path(
        "progress/measurements/<uuid:pk>/",
        views.MeasurementDetailView.as_view(),
        name="measurement-detail",
    ),
]
