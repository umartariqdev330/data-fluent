from django.urls import path

from . import views

urlpatterns = [
    path("overview/", views.overview),
    path("users/", views.user_list),
    path("users/<str:user_id>/", views.user_detail),
    path("feedback/", views.feedback),
]
