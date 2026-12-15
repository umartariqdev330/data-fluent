"""Django settings. All secrets come from environment variables (see .env.example)."""

import os
import sys
from pathlib import Path

from django.core.exceptions import ImproperlyConfigured
from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")


def env(name, default=None, required=False):
    value = os.environ.get(name, default)
    if required and not value:
        raise ImproperlyConfigured(f"Environment variable {name} is required.")
    return value


def env_bool(name, default=False):
    return str(env(name, default)).lower() in ("1", "true", "yes", "on")


def env_list(name, default=""):
    return [item.strip() for item in env(name, default).split(",") if item.strip()]


SECRET_KEY = env("DJANGO_SECRET_KEY", required=True)
DEBUG = env_bool("DJANGO_DEBUG", False)
ALLOWED_HOSTS = env_list("DJANGO_ALLOWED_HOSTS", "localhost,127.0.0.1")

INSTALLED_APPS = [
    "project.mongo_apps.MongoContentTypesConfig",
    "project.mongo_apps.MongoAuthConfig",
    "django.contrib.staticfiles",
    "rest_framework",
    "corsheaders",
    "database",
]

MIDDLEWARE = [
    "corsheaders.middleware.CorsMiddleware",
    "django.middleware.security.SecurityMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "project.urls"
WSGI_APPLICATION = "project.wsgi.application"
ASGI_APPLICATION = "project.asgi.application"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [],
        "APP_DIRS": True,
        "OPTIONS": {"context_processors": []},
    }
]

# --- Application database (MongoDB) -----------------------------------------
# This is the app's own storage (users, tokens, saved connections, chats).
# It is NOT one of the external databases users connect to via the chatbot.
DATABASES = {
    "default": {
        "ENGINE": "django_mongodb_backend",
        "HOST": env("MONGODB_URI", "mongodb://localhost:27017"),
        "NAME": env("MONGODB_DB_NAME", "datafluent"),
    }
}
DEFAULT_AUTO_FIELD = "django_mongodb_backend.fields.ObjectIdAutoField"
# Built-in apps ship SQL-oriented migrations; MongoDB-compatible ones live here.
MIGRATION_MODULES = {
    "auth": "mongo_migrations.auth",
    "contenttypes": "mongo_migrations.contenttypes",
}

AUTH_USER_MODEL = "database.User"
AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator", "OPTIONS": {"min_length": 8}},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "en-us"
TIME_ZONE = env("TIME_ZONE", "UTC")  # used for times in reports, e.g. "Asia/Karachi"
USE_I18N = False
USE_TZ = True
STATIC_URL = "static/"

# --- REST framework -----------------------------------------------------------
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": ["api.authentication.BearerTokenAuthentication"],
    "DEFAULT_PERMISSION_CLASSES": ["rest_framework.permissions.IsAuthenticated"],
    "DEFAULT_RENDERER_CLASSES": ["rest_framework.renderers.JSONRenderer"],
    "DEFAULT_PARSER_CLASSES": ["rest_framework.parsers.JSONParser"],
    "EXCEPTION_HANDLER": "api.errors.exception_handler",
    "DEFAULT_THROTTLE_RATES": {"auth": "10/min", "chat": "30/min", "share": "30/min"},
    "UNAUTHENTICATED_USER": None,
}

CACHES = {"default": {"BACKEND": "django.core.cache.backends.locmem.LocMemCache"}}

# --- CORS (Flutter web dev server runs on a random localhost port) -----------
CORS_ALLOWED_ORIGINS = env_list("CORS_ALLOWED_ORIGINS")
CORS_ALLOWED_ORIGIN_REGEXES = [r"^http://(localhost|127\.0\.0\.1)(:\d+)?$"] if DEBUG else []

# --- Security for stored credentials and external connections ----------------
CREDENTIALS_ENCRYPTION_KEY = env("CREDENTIALS_ENCRYPTION_KEY", required=True)
AUTH_TOKEN_TTL_HOURS = int(env("AUTH_TOKEN_TTL_HOURS", "72"))
# Allow external DB hosts on private/loopback networks (useful in local dev only).
ALLOW_PRIVATE_DB_HOSTS = env_bool("ALLOW_PRIVATE_DB_HOSTS", False)

# --- Email (password reset codes) ---------------------------------------------
# The development default prints emails to the server console. Use SMTP in production.
EMAIL_BACKEND = env("EMAIL_BACKEND", "django.core.mail.backends.console.EmailBackend")
EMAIL_HOST = env("EMAIL_HOST", "")
EMAIL_PORT = int(env("EMAIL_PORT", "587"))
EMAIL_HOST_USER = env("EMAIL_HOST_USER", "")
EMAIL_HOST_PASSWORD = env("EMAIL_HOST_PASSWORD", "")
EMAIL_USE_TLS = env_bool("EMAIL_USE_TLS", True)
EMAIL_TIMEOUT = 10
DEFAULT_FROM_EMAIL = env("DEFAULT_FROM_EMAIL", "DataFluent <no-reply@datafluent.local>")
# Shown in Settings > Contact support (optional).
SUPPORT_EMAIL = env("SUPPORT_EMAIL", "")

# --- Query execution limits ---------------------------------------------------
QUERY_TIMEOUT_SECONDS = int(env("QUERY_TIMEOUT_SECONDS", "15"))
CONNECT_TIMEOUT_SECONDS = int(env("CONNECT_TIMEOUT_SECONDS", "10"))
QUERY_MAX_ROWS = int(env("QUERY_MAX_ROWS", "500"))
# Rows a chat answer may return. High so users see full results, but bounded so one query on a
# huge table can't exhaust memory.
CHAT_MAX_ROWS = int(env("CHAT_MAX_ROWS", "10000"))

# --- Scheduled reports ------------------------------------------------------------
# Generated files hold query results, so they are encrypted and kept outside the code folders.
REPORTS_DIR = Path(env("REPORTS_DIR") or BASE_DIR / "storage" / "reports")
REPORT_RETENTION_DAYS = int(env("REPORT_RETENTION_DAYS", "30"))
# Uploaded CSV/Excel files (stored encrypted as SQLite databases) and their size limit.
UPLOADS_DIR = Path(env("UPLOADS_DIR") or BASE_DIR / "storage" / "uploads")
MAX_UPLOAD_MB = int(env("MAX_UPLOAD_MB", "10"))
DATA_UPLOAD_MAX_MEMORY_SIZE = (MAX_UPLOAD_MB + 1) * 1024 * 1024
FILE_UPLOAD_MAX_MEMORY_SIZE = DATA_UPLOAD_MAX_MEMORY_SIZE

# --- AI usage costs (USD per million tokens) for the usage screen and admin panel ----
LLM_INPUT_COST_PER_MILLION = float(env("LLM_INPUT_COST_PER_MILLION", "0.15"))
LLM_OUTPUT_COST_PER_MILLION = float(env("LLM_OUTPUT_COST_PER_MILLION", "0.60"))
# Public share links for reports stay valid for at most this many days.
SHARE_LINK_MAX_DAYS = int(env("SHARE_LINK_MAX_DAYS", "30"))
# Runs due reports inside the web server process. Safe with several workers: each run is claimed first.
REPORT_SCHEDULER_ENABLED = env_bool("REPORT_SCHEDULER_ENABLED", True) and "test" not in sys.argv
REPORT_SCHEDULER_INTERVAL_SECONDS = int(env("REPORT_SCHEDULER_INTERVAL_SECONDS", "60"))

# --- LLM provider (OpenAI) -----------------------------------------------------
OPENAI_API_KEY = env("OPENAI_API_KEY", "")
LLM_MODEL = env("LLM_MODEL", "gpt-5.5")
LLM_EFFORT = env("LLM_EFFORT", "medium")

# Never log request bodies, credentials or query results.
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "handlers": {"console": {"class": "logging.StreamHandler"}},
    "root": {"handlers": ["console"], "level": env("LOG_LEVEL", "INFO")},
    "loggers": {name: {"level": "WARNING"} for name in ("pymongo", "httpx", "httpx2", "openai")},
}

if not DEBUG:
    SECURE_CONTENT_TYPE_NOSNIFF = True
    SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")

# Fast password hashing for the test suite only.
if "test" in sys.argv:
    PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]
