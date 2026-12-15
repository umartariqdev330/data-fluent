from django.urls import path

from . import views

urlpatterns = [
    path("", views.team),
    path("<str:member_id>/", views.member_detail),
    path("<str:member_id>/accept/", views.accept_invitation),
    path("<str:member_id>/decline/", views.decline_invitation),
]
