from django.urls import path

from . import views

urlpatterns = [
    path("", views.notification_list),
    path("unread-count/", views.unread_count),
    path("read/", views.mark_read),
]
