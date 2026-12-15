from django.urls import path

from . import views

urlpatterns = [
    path("register/", views.register),
    path("login/", views.login),
    path("2fa/verify/", views.two_factor_verify),
    path("2fa/setup/", views.two_factor_setup),
    path("2fa/enable/", views.two_factor_enable),
    path("2fa/disable/", views.two_factor_disable),
    path("2fa/recovery-codes/", views.two_factor_recovery_codes),
    path("logout/", views.logout),
    path("me/", views.me),
    path("change-password/", views.change_password),
    path("sessions/", views.sessions),
    path("sessions/<str:session_id>/", views.session_detail),
    path("password-reset/", views.password_reset_request),
    path("password-reset/confirm/", views.password_reset_confirm),
]
