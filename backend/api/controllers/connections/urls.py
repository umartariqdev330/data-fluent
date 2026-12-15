from django.urls import path

from . import views

urlpatterns = [
    path("", views.connection_list),
    path("test/", views.test_new_connection),
    path("upload/", views.upload_file),
    path("<str:connection_id>/", views.connection_detail),
    path("<str:connection_id>/test/", views.test_connection),
    path("<str:connection_id>/databases/", views.connection_databases),
    path("<str:connection_id>/schema/", views.connection_schema),
]
