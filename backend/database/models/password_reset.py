from django.db import models


class PasswordResetCode(models.Model):
    """A short-lived, single-use code emailed to reset a password. Only a hash is stored."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="reset_codes")
    code_hash = models.CharField(max_length=64)
    expires_at = models.DateTimeField()
    attempts = models.PositiveSmallIntegerField(default=0)
    used = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "password_reset_codes"
        ordering = ["-created_at"]
