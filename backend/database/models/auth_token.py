from django.db import models


class AuthToken(models.Model):
    """API session token. Only a SHA-256 hash of the token is stored."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="tokens")
    key_hash = models.CharField(max_length=64, unique=True)
    # Short description of the client (from the User-Agent), shown in "Active sessions".
    device = models.CharField(max_length=120, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField()

    class Meta:
        db_table = "auth_tokens"
