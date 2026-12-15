"""Models for dashboards, alerts, notifications, glossary, teams, usage, sharing and sign-in challenges."""

from django.db import models


class PinnedChart(models.Model):
    """A chat answer pinned to the dashboard. Its query is re-run (validated) to show live data."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="pinned_charts")
    connection = models.ForeignKey("database.DatabaseConnection", on_delete=models.CASCADE, related_name="pins")
    title = models.CharField(max_length=150)
    question = models.TextField(blank=True)
    query = models.TextField()
    # Which of the answer's charts to show (index into build_visuals of the live result).
    chart_index = models.PositiveIntegerField(default=0)
    position = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "pinned_charts"
        ordering = ["position", "-created_at"]


class GlossaryTerm(models.Model):
    """A business definition the AI uses when writing queries (e.g. "revenue = delivered order totals")."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="glossary_terms")
    # Empty: applies to every database of this user.
    connection = models.ForeignKey(
        "database.DatabaseConnection", on_delete=models.CASCADE, null=True, blank=True, related_name="glossary_terms"
    )
    term = models.CharField(max_length=100)
    definition = models.TextField(max_length=1000)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = "glossary_terms"
        ordering = ["term"]


class AlertOperator(models.TextChoices):
    GT = "gt", "is above"
    LT = "lt", "is below"
    GTE = "gte", "is at least"
    LTE = "lte", "is at most"
    CHANGE_UP = "change_up_pct", "rises by % since last check"
    CHANGE_DOWN = "change_down_pct", "falls by % since last check"


class AlertFrequency(models.TextChoices):
    HOURLY = "hourly", "Every hour"
    DAILY = "daily", "Every day"


class Alert(models.Model):
    """Watches one number from a validated query and notifies the user when a condition is met."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="alerts")
    connection = models.ForeignKey("database.DatabaseConnection", on_delete=models.CASCADE, related_name="alerts")
    name = models.CharField(max_length=150)
    question = models.TextField(blank=True)
    query = models.TextField()
    # Result column to watch; "__rows__" watches the number of rows instead.
    column = models.CharField(max_length=200)
    operator = models.CharField(max_length=20, choices=AlertOperator.choices)
    threshold = models.FloatField()
    frequency = models.CharField(max_length=10, choices=AlertFrequency.choices, default=AlertFrequency.DAILY)
    recipient_email = models.EmailField(blank=True)
    is_enabled = models.BooleanField(default=True)
    last_value = models.FloatField(null=True, blank=True)
    last_checked_at = models.DateTimeField(null=True, blank=True)
    last_triggered_at = models.DateTimeField(null=True, blank=True)
    last_status = models.CharField(max_length=20, blank=True)  # ok, triggered, error
    last_error = models.CharField(max_length=500, blank=True)
    next_check_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = "alerts"
        ordering = ["-created_at"]


class Notification(models.Model):
    """In-app notification (alerts, finished reports, team invitations)."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="notifications")
    kind = models.CharField(max_length=30)  # alert, report, team, system
    title = models.CharField(max_length=200)
    body = models.TextField(blank=True)
    # What the notification opens in the app, e.g. ("report", "<id>").
    link_type = models.CharField(max_length=30, blank=True)
    link_id = models.CharField(max_length=50, blank=True)
    read = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "notifications"
        ordering = ["-created_at"]


class TeamRole(models.TextChoices):
    ADMIN = "admin", "Admin"
    ANALYST = "analyst", "Analyst"
    VIEWER = "viewer", "Viewer"


class TeamMember(models.Model):
    """Someone the owner shares their databases with. Pending until the invited person accepts."""

    owner = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="team_members")
    member = models.ForeignKey(
        "database.User", on_delete=models.CASCADE, null=True, blank=True, related_name="memberships"
    )
    email = models.EmailField()
    role = models.CharField(max_length=10, choices=TeamRole.choices, default=TeamRole.VIEWER)
    status = models.CharField(max_length=10, default="pending")  # pending, active
    invited_at = models.DateTimeField(auto_now_add=True)
    joined_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        db_table = "team_members"
        ordering = ["-invited_at"]


class UsageEvent(models.Model):
    """One billable action (a question, insights, a cross-database query) and its AI token use."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="usage_events")
    kind = models.CharField(max_length=30)
    ai_calls = models.PositiveIntegerField(default=0)
    input_tokens = models.PositiveIntegerField(default=0)
    output_tokens = models.PositiveIntegerField(default=0)
    cost_usd = models.FloatField(default=0)
    ok = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "usage_events"
        ordering = ["-created_at"]


class ShareLink(models.Model):
    """A time-limited, revocable download link for one answer's report (PDF or Excel)."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="share_links")
    message = models.ForeignKey("database.Message", on_delete=models.CASCADE, related_name="share_links")
    token_hash = models.CharField(max_length=64, unique=True)
    file_format = models.CharField(max_length=10, default="pdf")  # pdf, excel
    expires_at = models.DateTimeField()
    revoked = models.BooleanField(default=False)
    downloads = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = "share_links"
        ordering = ["-created_at"]


class LoginChallenge(models.Model):
    """Second sign-in step for accounts with two-factor authentication."""

    user = models.ForeignKey("database.User", on_delete=models.CASCADE, related_name="login_challenges")
    token_hash = models.CharField(max_length=64, unique=True)
    device = models.CharField(max_length=300, blank=True)
    attempts = models.PositiveIntegerField(default=0)
    expires_at = models.DateTimeField()

    class Meta:
        db_table = "login_challenges"
