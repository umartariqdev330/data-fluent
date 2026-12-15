from django.core.management.base import BaseCommand, CommandError

from database.models import User


class Command(BaseCommand):
    help = "Give an existing account access to the admin panel (or remove it with --remove)."

    def add_arguments(self, parser):
        parser.add_argument("email")
        parser.add_argument("--remove", action="store_true", help="Remove admin access instead.")

    def handle(self, *args, **options):
        user = User.objects.filter(email=options["email"].strip().lower()).first()
        if user is None:
            raise CommandError("No account with that email.")
        user.is_staff = not options["remove"]
        user.save(update_fields=["is_staff"])
        state = "now has" if user.is_staff else "no longer has"
        self.stdout.write(self.style.SUCCESS(f"{user.email} {state} admin access."))
