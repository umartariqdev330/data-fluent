from django.urls import path

from . import views

urlpatterns = [
    path("config/", views.config),
    path("feedback/", views.feedback),
    path("usage/", views.my_usage),
]
