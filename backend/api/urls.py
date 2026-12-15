from django.urls import include, path

urlpatterns = [
    path("auth/", include("api.controllers.auth.urls")),
    path("connections/", include("api.controllers.connections.urls")),
    path("chat/", include("api.controllers.chatbot.urls")),
    path("dashboard/", include("api.controllers.dashboard.urls")),
    path("reports/", include("api.controllers.reports.urls")),
    path("team/", include("api.controllers.team.urls")),
    path("admin-panel/", include("api.controllers.admin_panel.urls")),
    path("share/", include("api.controllers.sharing.urls")),
    path("app/", include("api.controllers.app.urls")),
]
