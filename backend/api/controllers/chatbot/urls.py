from django.urls import path

from api.controllers.sharing import views as sharing_views

from . import views

urlpatterns = [
    path("messages/", views.send_message),
    path("messages/<str:message_id>/export/", views.export_message),
    path("messages/<str:message_id>/feedback/", views.message_feedback),
    path("messages/<str:message_id>/share/", sharing_views.create_link),
    path("share-links/", sharing_views.link_list),
    path("share-links/<str:link_id>/", sharing_views.revoke_link),
    path("conversations/", views.conversation_list),
    path("conversations/<str:conversation_id>/", views.conversation_detail),
]
