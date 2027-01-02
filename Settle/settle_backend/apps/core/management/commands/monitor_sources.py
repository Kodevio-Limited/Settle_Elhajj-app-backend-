"""Check official source URLs for changes; create content-updated notices when hash changes."""
import hashlib
import urllib.request
from datetime import date

from django.core.management.base import BaseCommand
from django.utils import timezone

from apps.content.models import OfficialSource, Task
from apps.core.models import ContentStatus
from apps.ops.models import ContentUpdateNotice


class Command(BaseCommand):
    help = "Fetch each official source URL, hash the page, and flag changes for review."

    def handle(self, *args, **options):
        checked = changed = errors = 0
        for src in OfficialSource.objects.exclude(url="").order_by("publisher", "title"):
            checked += 1
            try:
                req = urllib.request.Request(src.url, headers={"User-Agent": "SettleSourceMonitor/1.0"})
                with urllib.request.urlopen(req, timeout=12) as resp:
                    body = resp.read(400000)
                new_hash = hashlib.sha256(body).hexdigest()
                old_hash = src.content_hash
                src.last_checked = timezone.now()
                if old_hash and old_hash != new_hash:
                    changed += 1
                    for task in Task.objects.filter(source=src, status=ContentStatus.PUBLISHED):
                        ContentUpdateNotice.objects.create(
                            task=task,
                            summary=f"Official source changed: {src.title or src.publisher}. Review and verify the task steps.",
                        )
                if not old_hash:
                    src.content_hash = new_hash
                elif old_hash != new_hash:
                    src.content_hash = new_hash
                src.last_verified = date.today()
                src.save(update_fields=["last_checked", "content_hash", "last_verified"])
                self.stdout.write(f"OK {src.publisher}: {src.title} ({new_hash[:8]})")
            except Exception as exc:
                errors += 1
                self.stdout.write(f"ERR {src.publisher}: {src.title} -> {exc}")
        self.stdout.write(self.style.SUCCESS(f"Source monitor: checked={checked} changed={changed} errors={errors}"))
