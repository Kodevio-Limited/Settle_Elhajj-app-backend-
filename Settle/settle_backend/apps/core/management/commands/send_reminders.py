"""Deliver due reminders (email via configured SMTP; APNs/FCM requires credentials)."""
import time
from django.conf import settings
from django.core.mail import send_mail
from django.core.management.base import BaseCommand
from django.utils import timezone

from apps.planner.models import Reminder


class Command(BaseCommand):
    help = "Send due email reminders and mark them sent. Run once (cron) or with --loop."

    def add_arguments(self, parser):
        parser.add_argument("--loop", action="store_true", help="Keep running every --interval seconds")
        parser.add_argument("--interval", type=int, default=60)

    def _run_once(self):
        due = Reminder.objects.filter(sent_at__isnull=True, fire_at__lte=timezone.now()).select_related(
            "member_task__member__household__owner", "member_task__task")
        sent = skipped = failed = 0
        for r in due:
            owner = r.member_task.member.household.owner
            task = r.member_task.task
            if owner.paused or not owner.email:
                skipped += 1
                continue
            try:
                send_mail(
                    subject=f"Settle reminder: {task.title}",
                    message=(
                        f"Hello,\n\nThis is your Settle reminder for: {task.title}\n"
                        f"For: {r.member_task.member.nickname}\n\nOpen Settle to see the step and checklist.\n"
                    ),
                    from_email=getattr(settings, "DEFAULT_FROM_EMAIL", "no-reply@settle.app"),
                    recipient_list=[owner.email],
                    fail_silently=False,
                )
                r.sent_at = timezone.now()
                r.save(update_fields=["sent_at"])
                sent += 1
            except Exception as exc:
                failed += 1
                self.stdout.write(f"ERR reminder {r.id}: {exc}")
        self.stdout.write(self.style.SUCCESS(f"Reminders: due={due.count()} sent={sent} skipped={skipped} failed={failed}"))

    def handle(self, *args, **options):
        if options["loop"]:
            while True:
                self._run_once()
                time.sleep(max(10, options["interval"]))
        else:
            self._run_once()
