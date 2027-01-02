"""Idempotent content top-ups: official source metadata + the P.Eng. pathway (45th)."""
from datetime import date

from django.contrib.contenttypes.models import ContentType
from django.core.management.base import BaseCommand
from django.utils import timezone

from apps.content.models import BlockType, ContentBlock, OfficialSource
from apps.core.source_urls import official_url
from apps.pathways.models import Pathway, Profession, Regulator


def _ensure_pathway():
    prof, _ = Profession.objects.update_or_create(
        key="professional-engineer",
        defaults={"title": "Professional Engineer (P.Eng.)", "noc_code": "21300", "category": "Engineering"},
    )
    reg, _ = Regulator.objects.get_or_create(name="Professional Engineers Ontario (PEO)", province="ON")
    source, _ = OfficialSource.objects.update_or_create(
        key="professional-engineers-ontario-licensure",
        defaults={
            "publisher": "Professional Engineers Ontario (PEO)",
            "title": "Licensure requirements for internationally educated applicants",
            "url": "https://www.peo.on.ca/",
            "last_verified": date.today(),
        },
    )
    pathway, created = Pathway.objects.update_or_create(
        profession=prof, province="ON",
        defaults={"regulated": True, "regulator": reg, "source": source,
                  "status": "published", "design_screen": "OccupationPathway"},
    )
    ct = ContentType.objects.get_for_model(Pathway)
    if created or not ContentBlock.objects.filter(owner_ct=ct, owner_id=pathway.id).exists():
        ContentBlock.objects.filter(owner_ct=ct, owner_id=pathway.id).delete()
        blocks = [
            ("certificates", {"items": [
                {"name": "P.Eng. licence", "note": "PEO", "level": "required"},
                {"name": "Course-by-course degree assessment", "note": "WES or recognized body", "level": "required"},
                {"name": "Engineering Intern (EIT) status", "note": "PEO", "level": "optional"},
            ]}),
            ("steps", {"items": [
                "Get your degree assessed by WES or another recognized body.",
                "Apply to PEO and pass the good-character check.",
                "Complete engineering work experience as an EIT.",
                "Pass the NPPE ethics exam and receive your P.Eng. licence.",
            ]}),
            ("free_help", {"items": [
                {"title": "Global Experience Ontario", "body": "Free info for regulated professions and trades"},
                {"title": "Ontario Bridge Training Programs", "body": "Occupation-specific training and licensing support"},
            ]}),
            ("official_source", {"publisher": "Professional Engineers Ontario (PEO)",
                                 "title": "Licensure requirements for internationally educated applicants"}),
        ]
        for i, (btype, data) in enumerate(blocks):
            BlockType.objects.get_or_create(key=btype, defaults={"title": btype.title()})
            ContentBlock.objects.create(owner_ct=ct, owner_id=pathway.id, block_type_id=btype,
                                        sort_order=i, data=data, status="published")
    return created


class Command(BaseCommand):
    help = "Backfill official source URLs / last-verified dates and add the P.Eng. pathway (45 total)."

    def handle(self, *args, **options):
        updated = 0
        for src in OfficialSource.objects.all():
            changed = False
            if not src.url:
                src.url = official_url(src.publisher, src.title)
                changed = True
            if not src.last_verified:
                src.last_verified = date.today()
                changed = True
            if changed:
                src.save(update_fields=["url", "last_verified"])
                updated += 1
        peng_created = _ensure_pathway()
        self.stdout.write(self.style.SUCCESS(
            f"Content sync: {updated} sources backfilled; P.Eng pathway {'created' if peng_created else 'ok'}; "
            f"published pathways total={Pathway.objects.filter(status='published').count()}"
        ))
