from django.urls import path

from . import views

urlpatterns = [
    path("", views.report_list),
    path("from-answer/<str:message_id>/", views.report_from_answer),
    path("executions/", views.execution_list),
    path("executions/<str:execution_id>/download/", views.execution_download),
    path("executions/<str:execution_id>/retry/", views.execution_retry),
    path("<str:report_id>/", views.report_detail),
    path("<str:report_id>/run/", views.report_run),
    path("<str:report_id>/toggle/", views.report_toggle),
]
