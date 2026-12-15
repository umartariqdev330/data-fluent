import time

from django.conf import settings
from django.core.management.base import BaseCommand

from api.controllers.reports import scheduler, storage
from api.controllers.reports.services import run_due_reports


class Command(BaseCommand):
    help = "Run scheduled reports that are due (once, or continuously with --loop)."

    def add_arguments(self, parser):
        parser.add_argument("--loop", action="store_true", help="Keep checking every REPORT_SCHEDULER_INTERVAL_SECONDS.")

    def handle(self, *args, **options):
        if options["loop"]:
            self.stdout.write(f"Checking for due reports every {settings.REPORT_SCHEDULER_INTERVAL_SECONDS}s...")
            last_cleanup = 0.0
            while True:
                last_cleanup = scheduler.tick(last_cleanup)
                time.sleep(settings.REPORT_SCHEDULER_INTERVAL_SECONDS)

        executed = run_due_reports()
        removed = storage.delete_expired()
        self.stdout.write(self.style.SUCCESS(f"Ran {len(executed)} due report(s); removed {removed} expired file(s)."))
