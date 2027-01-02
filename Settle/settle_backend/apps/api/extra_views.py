"""Admin APIs for translations, rules builder, analytics, settings, notices, sources monitor."""
import json
import uuid
from django.core.management import call_command
from django.db.models import Count
from django.utils.dateparse import parse_datetime
from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.response import Response
from rest_framework.exceptions import NotFound, ValidationError

from apps.accounts.models import User
from apps.content.models import Stage, Task, TaskDependency
from apps.core.models import AppSetting, ContentStatus, Translation
from apps.households.models import Household, HouseholdMember
from apps.ops.models import ContentReport, ContentUpdateNotice
from apps.partners.models import Offer, OfferClick
from apps.planner.models import MemberTask, Reminder
from apps.planner.rules import rule_matches, tasks_for_province
from .helpers import IsDashboardAdmin, log_admin, user_dict, household_dict

VALID_LANGS = ("en", "fr", "ar")
VALID_FIELDS = ("title", "summary", "description", "name", "text", "value")


# ---------------- Translations ----------------
def _translation_dict(t):
    return {"id": t.id, "entity_type": t.entity_type, "entity_id": str(t.entity_id),
            "field": t.field, "lang": t.lang, "value": t.value}


@api_view(["GET", "POST"])
@permission_classes([IsDashboardAdmin])
def translations_api(request):
    if request.method == "GET":
        qs = Translation.objects.all().order_by("entity_type", "entity_id", "field", "lang")
        lang = request.query_params.get("lang")
        entity_type = request.query_params.get("entity_type")
        if lang:
            qs = qs.filter(lang=lang)
        if entity_type:
            qs = qs.filter(entity_type=entity_type)
        return Response([_translation_dict(t) for t in qs[:500]])
    d = request.data or {}
    entity_type = str(d.get("entity_type") or "").strip()[:40]
    entity_id = d.get("entity_id")
    field = str(d.get("field") or "").strip()[:40]
    lang = str(d.get("lang") or "").strip().lower()[:5]
    value = d.get("value")
    if not entity_type or not entity_id or not field or lang not in VALID_LANGS or value is None:
        return Response({"detail": "entity_type, entity_id, field, lang (en/fr/ar) and value are required."},
                        status=status.HTTP_400_BAD_REQUEST)
    try:
        uuid.UUID(str(entity_id))
    except (ValueError, TypeError, AttributeError):
        return Response({"detail": "entity_id must be a valid UUID."}, status=status.HTTP_400_BAD_REQUEST)
    obj, created = Translation.objects.update_or_create(
        entity_type=entity_type, entity_id=entity_id, field=field, lang=lang,
        defaults={"value": str(value)},
    )
    log_admin(request, "translation", obj.entity_id,
              "create" if created else "update", after={"lang": lang, "field": field})
    return Response(_translation_dict(obj), status=status.HTTP_201_CREATED if created else status.HTTP_200_OK)


@api_view(["GET", "PATCH", "DELETE"])
@permission_classes([IsDashboardAdmin])
def translation_detail(request, pk):
    try:
        tr = Translation.objects.get(pk=pk)
    except Translation.DoesNotExist:
        raise NotFound("Translation not found")
    if request.method == "GET":
        return Response(_translation_dict(tr))
    if request.method == "PATCH":
        d = request.data or {}
        if "value" in d:
            tr.value = str(d["value"])
        if "lang" in d and d["lang"] in VALID_LANGS:
            tr.lang = d["lang"]
        if "field" in d:
            tr.field = str(d["field"])[:40]
        tr.save()
        log_admin(request, "translation", tr.entity_id, "update")
        return Response(_translation_dict(tr))
    tr_entity_id = tr.entity_id
    tr.delete()
    log_admin(request, "translation", tr_entity_id, "delete")
    return Response({"status": "deleted"})


@api_view(["GET"])
@permission_classes([IsDashboardAdmin])
def translations_entities(request):
    """List content items the admin can translate (tasks, stages, guides, pathways, places)."""
    tasks = [{"entity_type": "task", "entity_id": str(t.id), "label": f"Task: {t.title}", "fields": ["title", "summary"]}
             for t in Task.objects.exclude(status=ContentStatus.ARCHIVED).order_by("title")[:300]]
    stages = [{"entity_type": "stage", "entity_id": str(s.id), "label": f"Stage: {s.title}", "fields": ["title", "description"]}
              for s in Stage.objects.all().order_by("sort_order")]
    return Response({"items": stages + tasks, "langs": VALID_LANGS, "fields": VALID_FIELDS})


# ---------------- Personalization rules builder (STARTER) ----------------
def _rule_dict(t):
    return {
        "id": str(t.id), "key": t.key, "title": t.title, "stage_key": t.stage.key if t.stage else "",
        "applies_to": t.applies_to, "rule": t.rule, "why": t.why_reasons,
        "requires": list(TaskDependency.objects.filter(task=t).values_list("requires__key", flat=True)),
        "status": t.status,
    }


@api_view(["GET"])
@permission_classes([IsDashboardAdmin])
def rules_api(request):
    qs = Task.objects.exclude(status=ContentStatus.ARCHIVED).select_related("stage").order_by("stage__sort_order", "sort_order")
    return Response([_rule_dict(t) for t in qs])


@api_view(["PATCH"])
@permission_classes([IsDashboardAdmin])
def rule_detail(request, task_id):
    task = Task.objects.filter(id=task_id).first()
    if not task:
        raise NotFound("Task not found")
    d = request.data or {}
    if "rule" in d:
        if not isinstance(d["rule"], dict):
            return Response({"detail": "rule must be a JSON object."}, status=status.HTTP_400_BAD_REQUEST)
        task.rule = d["rule"]
    if "applies_to" in d:
        applies = str(d["applies_to"] or "")
        if applies not in ("", "adult", "child", "student"):
            return Response({"detail": "applies_to must be '', adult, child or student."}, status=status.HTTP_400_BAD_REQUEST)
        task.applies_to = applies
    if "why" in d and isinstance(d["why"], list):
        task.why_reasons = [str(x) for x in d["why"]][:10]
    task.save()
    log_admin(request, "task", task.id, "rule_update", after={"rule": task.rule, "applies_to": task.applies_to})
    return Response(_rule_dict(task))


@api_view(["POST"])
@permission_classes([IsDashboardAdmin])
def rules_test(request):
    """Simulate the rules engine for a sample profile (no DB writes)."""
    d = request.data or {}
    province = str(d.get("province") or "ON").upper()[:2]
    move_stage = str(d.get("move_stage") or "arrived")
    priorities = d.get("priorities") if isinstance(d.get("priorities"), list) else []
    members_in = d.get("members")
    if not isinstance(members_in, list) or not members_in:
        members_in = [{"role": "adult", "flags": {}}]
    household = Household(province=province, move_stage=move_stage, priorities=priorities)
    members = []
    for i, m in enumerate(members_in):
        members.append(HouseholdMember(
            household=household,
            role=str(m.get("role") or "adult"),
            nickname=str(m.get("name") or f"Member {i + 1}"),
            flags=m.get("flags") if isinstance(m.get("flags"), dict) else {},
        ))
    out = []
    for t in tasks_for_province(province):
        matched_for = []
        reasons = []
        for m in members:
            if t.applies_to and t.applies_to != m.role:
                continue
            if rule_matches(t.rule, household, m):
                matched_for.append(m.nickname)
                reasons.extend(t.why_reasons or [])
        if matched_for:
            out.append({
                "key": t.key, "title": t.title, "stage_key": t.stage.key if t.stage else "",
                "stage_title": t.stage.title if t.stage else "", "members": matched_for,
                "why": list(dict.fromkeys(reasons)) or (t.why_reasons or []),
                "location_mode": t.location_mode,
            })
    return Response({"province": province, "move_stage": move_stage, "count": len(out), "tasks": out})


# ---------------- Analytics (STARTER, real aggregate numbers only) ----------------
@api_view(["GET"])
@permission_classes([IsDashboardAdmin])
def analytics_api(request):
    app_users = User.objects.filter(admin_role="", deleted_at__isnull=True)
    total_app_users = app_users.count()
    households = Household.objects.all()
    household_count = households.count()
    with_household = households.values("owner_id").distinct().count()
    onboarding_pct = round((with_household / total_app_users * 100), 1) if total_app_users else 0
    total_member_tasks = MemberTask.objects.count()
    done_member_tasks = MemberTask.objects.filter(state=MemberTask.State.DONE).count()
    task_pct = round((done_member_tasks / total_member_tasks * 100), 1) if total_member_tasks else 0
    stage_dist = list(households.values("move_stage").annotate(count=Count("id")).order_by("-count"))
    reminders_total = Reminder.objects.count()
    reminders_sent = Reminder.objects.filter(sent_at__isnull=False).count()
    clicks = []
    for o in Offer.objects.annotate(click_count=Count("clicks")).select_related("partner").order_by("-click_count")[:20]:
        clicks.append({"id": str(o.id), "title": o.title, "partner": o.partner.name if o.partner else "",
                       "clicks": o.click_count})
    return Response({
        "users": {"total": total_app_users, "with_household": with_household, "onboarding_completion_percent": onboarding_pct},
        "tasks": {"member_tasks_total": total_member_tasks, "done": done_member_tasks, "completion_percent": task_pct},
        "households": {"total": household_count, "move_stage": stage_dist},
        "reminders": {"total": reminders_total, "sent": reminders_sent},
        "offer_clicks": clicks,
        "content": {
            "published_tasks": Task.objects.filter(status=ContentStatus.PUBLISHED).count(),
            "open_reports": ContentReport.objects.filter(status="open").count(),
            "notices": ContentUpdateNotice.objects.count(),
        },
    })


# ---------------- App settings / feature flags (STARTER) ----------------
@api_view(["GET", "PATCH"])
@permission_classes([IsDashboardAdmin])
def settings_api(request):
    if request.method == "GET":
        settings = {s.key: s.value for s in AppSetting.objects.all().order_by("key")}
        return Response({"settings": settings})
    d = request.data or {}
    values = d.get("settings") if isinstance(d.get("settings"), dict) else d
    if not isinstance(values, dict):
        return Response({"detail": "Send JSON object of key -> value."}, status=status.HTTP_400_BAD_REQUEST)
    saved = {}
    for key, value in values.items():
        key = str(key)[:60]
        if not key:
            continue
        obj, _ = AppSetting.objects.update_or_create(key=key, defaults={"value": value})
        saved[key] = obj.value
    log_admin(request, "settings", uuid.UUID("00000000-0000-0000-0000-000000000001"), "update", after={"keys": list(saved.keys())})
    return Response({"settings": saved})


@api_view(["GET"])
def public_settings(request):
    return Response({"settings": {s.key: s.value for s in AppSetting.objects.all().order_by("key")}})


# ---------------- Content-updated notices (admin) ----------------
@api_view(["GET", "POST"])
@permission_classes([IsDashboardAdmin])
def notices_api(request):
    if request.method == "GET":
        qs = ContentUpdateNotice.objects.select_related("task").order_by("-created_at")
        return Response([{"id": str(n.id), "task_id": str(n.task_id), "task_key": n.task.key,
                          "task_title": n.task.title, "summary": n.summary,
                          "created_at": n.created_at.isoformat()} for n in qs[:100]])
    d = request.data or {}
    task = None
    if d.get("task_id"):
        task = Task.objects.filter(id=d["task_id"]).first()
    if task is None and d.get("task_key"):
        task = Task.objects.filter(key=d["task_key"]).order_by("-id").first()
    if not task:
        return Response({"detail": "Valid task_id or task_key is required."}, status=status.HTTP_400_BAD_REQUEST)
    summary = str(d.get("summary") or "").strip()
    if not summary:
        return Response({"detail": "summary is required."}, status=status.HTTP_400_BAD_REQUEST)
    notice = ContentUpdateNotice.objects.create(task=task, summary=summary)
    log_admin(request, "content_update_notice", notice.id, "create", after={"task_key": task.key})
    return Response({"id": str(notice.id), "task_key": task.key, "summary": notice.summary,
                     "created_at": notice.created_at.isoformat()}, status=status.HTTP_201_CREATED)


@api_view(["DELETE"])
@permission_classes([IsDashboardAdmin])
def notice_detail(request, notice_id):
    notice = ContentUpdateNotice.objects.filter(id=notice_id).first()
    if not notice:
        raise NotFound("Notice not found")
    nid = notice.id
    notice.delete()
    log_admin(request, "content_update_notice", nid, "delete")
    return Response({"status": "deleted"})


@api_view(["POST"])
@permission_classes([IsDashboardAdmin])
def sources_check(request):
    """Run the source monitor on demand and return a summary."""
    from io import StringIO
    out = StringIO()
    try:
        call_command("monitor_sources", stdout=out)
        summary = out.getvalue()
    except Exception as exc:
        return Response({"detail": f"Source check failed: {exc}"}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)
    return Response({"status": "completed", "output": summary[-8000:]})
