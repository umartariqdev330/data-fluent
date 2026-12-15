"""Background loop that runs due reports and removes expired report files.

It starts with the web server (see database.apps). Several server processes may each run
it: run_due_reports claims every run before starting it, so nothing runs twice. To run the
loop as its own process instead, set REPORT_SCHEDULER_ENABLED=false for the web server and
start `python manage.py run_scheduled_reports --loop`.
"""

import logging
import os
import sys
import threading
import time

from django.conf import settings
from django.db import close_old_connections

logger = logging.getLogger(__name__)

CLEANUP_EVERY_SECONDS = 3600

_started = False
_lock = threading.Lock()


def start_if_serving():
    """Start the loop in a daemon thread when this process is a web server."""
    global _started
    if not settings.REPORT_SCHEDULER_ENABLED or not _is_web_server():
        return
    with _lock:
        if _started:
            return
        _started = True
    threading.Thread(target=run_forever, name="report-scheduler", daemon=True).start()
    logger.info("Report scheduler started (every %ss).", settings.REPORT_SCHEDULER_INTERVAL_SECONDS)


def run_forever():
    last_cleanup = 0.0
    while True:
        time.sleep(settings.REPORT_SCHEDULER_INTERVAL_SECONDS)
        last_cleanup = tick(last_cleanup)


def tick(last_cleanup=0.0):
    """One pass: run due reports, and clean up expired files at most once an hour."""
    from api.controllers.alerts.services import run_due_alerts

    from . import services, storage

    try:
        services.run_due_reports()
        run_due_alerts()
        if time.time() - last_cleanup >= CLEANUP_EVERY_SECONDS:
            storage.delete_expired()
            last_cleanup = time.time()
    except Exception:
        logger.exception("Scheduled report check failed")
    finally:
        close_old_connections()
    return last_cleanup


def _is_web_server():
    if "runserver" in sys.argv:
        # With auto-reload, only the child process (RUN_MAIN) serves requests.
        return "--noreload" in sys.argv or os.environ.get("RUN_MAIN") == "true"
    program = os.path.basename(sys.argv[0]) if sys.argv else ""
    return any(name in program for name in ("gunicorn", "uvicorn", "daphne", "hypercorn", "waitress"))
