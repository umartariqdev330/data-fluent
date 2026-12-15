from django.urls import path

from . import views

urlpatterns = [
    path("", views.alert_list),
    path("from-answer/<str:message_id>/", views.alert_from_answer),
    path("<str:alert_id>/", views.alert_detail),
    path("<str:alert_id>/check/", views.alert_check),
]
