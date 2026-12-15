from django.urls import path

from . import views

urlpatterns = [
    path("overview/", views.dashboard_overview),
    path("pins/", views.pins),
    path("pins/<str:pin_id>/", views.pin_detail),
]
