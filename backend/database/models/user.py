from django.contrib.auth.base_user import AbstractBaseUser, BaseUserManager
from django.db import models
from django.utils import timezone


class UserManager(BaseUserManager):
    def create_user(self, email, password, name=""):
        user = self.model(email=self.normalize_email(email).lower(), name=name)
        user.set_password(password)
        user.save()
        return user


class User(AbstractBaseUser):
    """Application user. Stored in MongoDB; the primary key is the native `_id`."""

    email = models.EmailField(unique=True)
    name = models.CharField(max_length=120, blank=True)
    # Optional profile and business details shown on the profile screen.
    role = models.CharField(max_length=80, blank=True)
    business_name = models.CharField(max_length=120, blank=True)
    industry = models.CharField(max_length=80, blank=True)
    staff_size = models.CharField(max_length=20, blank=True)
    location = models.CharField(max_length=120, blank=True)
    is_active = models.BooleanField(default=True)
    # Can open the admin panel (set with `python manage.py make_admin <email>`).
    is_staff = models.BooleanField(default=False)
    date_joined = models.DateTimeField(default=timezone.now)
    # Two-factor sign-in (TOTP). Secrets are Fernet-encrypted; recovery codes are stored as hashes.
    two_factor_enabled = models.BooleanField(default=False)
    two_factor_secret = models.TextField(blank=True)
    two_factor_pending_secret = models.TextField(blank=True)
    recovery_code_hashes = models.JSONField(default=list, blank=True)

    objects = UserManager()

    USERNAME_FIELD = "email"
    EMAIL_FIELD = "email"

    class Meta:
        db_table = "users"
