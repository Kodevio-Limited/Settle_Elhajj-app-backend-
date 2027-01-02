"""Mobile app personal plan APIs: onboarding, household, plan, task state, ticks, reminders, saved, account."""
import hashlib
import uuid
from datetime import date, datetime, timedelta

from django.db import transaction
from django.utils import timezone
from rest_framework import status
from rest_framework.authtoken.models import Token
from rest_framework.decorators import api_view, permission_classes
from rest_framework.exceptions import NotFound, ValidationError
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from django.http import HttpResponse

from apps.accounts.models import AuthIdentity, Device
from apps.content.models import ChecklistItem, Task, TaskDependency
from apps.core.models import City, ContentStatus, Province
from apps.households.models import Household, HouseholdMember
from apps.ops.models import AuditLog, ContentUpdateNotice, DeletionJob, ExportJob
from apps.partners.models import Offer
from apps.places.models import Event, FreePass, Place
from apps.planner.models import (ChecklistTick, MemberTask, PlanChange, Reminder, SavedItem)
from apps.planner.rules import generate_plan, recalculate_plan, tasks_for_province
from .helpers import household_dict, latest_household, log_admin
from .pdf import build_export_pdf

PROVINCE_NAMES = {
    "ontario": "ON", "on": "ON", "british columbia": "BC", "bc": "BC",
    "alberta": "AB", "ab": "AB", "quebec": "QC", "québec": "QC", "qc": "QC",
    "manitoba": "MB", "mb": "MB", "saskatchewan": "SK", "sk": "SK",
    "nova scotia": "NS", "ns": "NS", "new brunswick": "NB", "nb": "NB",
    "newfoundland and labrador": "NL", "nl": "NL", "prince edward island": "PE", "pe": "PE",
    "yukon": "YT", "yt": "YT", "northwest territories": "NT", "nt": "NT", "nunavut": "NU", "nu": "NU",
}
MOVE_STAGES = {
    "exploring": "exploring", "still exploring": "exploring",
    "waiting": "waiting", "applied": "waiting", "appliedwaiting": "waiting", "applied_waiting": "waiting",
    "approved": "approved",
    "arrived": "arrived", "arrivedunder3months": "arrived", "arrived_under_3_months": "arrived",
    "settled": "settled", "settled3plus": "settled", "in_canada_3_plus_months": "settled",
}
MONTHS = {m: i + 1 for i, m in enumerate(
    ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october",
     "november", "december"])}


def _resolve_province(value):
    raw = str(value or "ON").strip().lower()
    return PROVINCE_NAMES.get(raw, (raw[:2].upper() if len(raw) >= 2 else "ON"))


def _resolve_move_stage(value):
    raw = str(value or "arrived").strip().lower().replace(" ", "").replace("-", "_")
    return MOVE_STAGES.get(raw, "arrived")


def _parse_arrival_month(value):
    if not value:
        return None
    if isinstance(value, date):
        return value
    text = str(value).strip().lower()
    try:
        return datetime.strptime(text[:10], "%Y-%m-%d").date()
    except Exception:
        pass
    month = None
    for name, num in MONTHS.items():
        if name[:3] in text:
            month = num
            break
    if not month:
        return None
    year = datetime.now().year
    for token in text.replace("-", " ").split():
        if token.isdigit() and len(token) == 4:
            year = int(token)
    return date(year, month, 1)


def _resolve_city(province_code, name):
    cleaned = str(name or "").strip()
    if not cleaned:
        return None
    short = cleaned.split("(")[0].strip()[:80] or cleaned[:80]
    city = City.objects.filter(province_id=province_code, name__iexact=short).first()
    if city:
        return city
    city = City.objects.filter(name__iexact=short).first()
    if city:
        return city
    province = Province.objects.filter(code=province_code).first()
    if not province:
        return None
    return City.objects.create(province=province, name=short[:80], active=True)


def _role_value(data):
    explicit = str(data.get("role") or "").strip().lower()
    if explicit in ("adult", "child", "student"):
        return explicit
    rel = str(data.get("relationship") or "").strip().lower()
    if rel in ("self", "partner", "adult", "parent", "other", "relative"):
        if data.get("is_student") or data.get("isStudent"):
            return "student"
        return "adult"
    if rel in ("child", "kid", "son", "daughter"):
        return "child"
    if rel in ("adultchild", "adult_child", "adult child", "student"):
        return "student"
    return "adult"


def _age_range(data):
    if data.get("age_range"):
        return str(data.get("age_range"))[:8]
    age = data.get("age")
    try:
        age = int(age)
    except (TypeError, ValueError):
        return ""
    if age < 4:
        return "<4"
    if age <= 5:
        return "4-5"
    if age <= 9:
        return "6-9"
    if age <= 11:
        return "10-11"
    if age <= 14:
        return "12-14"
    if age <= 17:
        return "15-17"
    return "18+"


def _member_from_payload(household, data):
    name = str(data.get("nickname") or data.get("name") or "Member").strip()[:40] or "Member"
    role = _role_value(data)
    rel = str(data.get("relationship") or "").strip().lower()[:20]
    if not rel:
        rel = {"adult": "adult", "child": "child", "student": "adultChild"}[role]
    flags = data.get("flags") or {}
    if data.get("isStudent") or data.get("is_student"):
        flags = {**flags, "is_student": True}
    return HouseholdMember.objects.create(
        household=household,
        role=role,
        nickname=name,
        relationship=rel,
        age_range=_age_range(data),
        immigration_status=str(data.get("immigration_status") or "")[:24],
        flags=flags,
        in_university_stream=bool(data.get("in_university_stream") or data.get("inUniversityStream") or role == "student"),
    )


def _member_upsert(household, data):
    """Update an existing member matched by id (if allowed) or nickname, else create."""
    member = None
    mid = data.get("id")
    if mid:
        try:
            member = household.members.filter(id=mid).first()
        except (ValueError, TypeError):
            member = None
    if member is None:
        name = str(data.get("nickname") or data.get("name") or "").strip()[:40]
        if name:
            member = household.members.filter(nickname__iexact=name).first()
    if member is None:
        return _member_from_payload(household, data), True
    if data.get("nickname") or data.get("name"):
        member.nickname = str(data.get("nickname") or data.get("name")).strip()[:40] or member.nickname
    if data.get("relationship"):
        member.relationship = str(data["relationship"])[:20]
    if data.get("role") or data.get("relationship") or data.get("is_student") or data.get("isStudent"):
        member.role = _role_value(data)
    if data.get("age_range") or data.get("age") is not None:
        member.age_range = _age_range(data)
    if data.get("immigration_status") is not None:
        member.immigration_status = str(data.get("immigration_status") or "")[:24]
    if data.get("flags") is not None:
        member.flags = data.get("flags") or {}
    if "in_university_stream" in data or "inUniversityStream" in data:
        member.in_university_stream = bool(data.get("in_university_stream") or data.get("inUniversityStream"))
    member.save()
    return member, False


def _user_for_request(request, allow_guest=False):
    if request.user.is_authenticated:
        return request.user, False
    if not allow_guest:
        return None, False
    username = f"guest_{uuid.uuid4().hex[:12]}"
    from django.contrib.auth import get_user_model
    user = get_user_model().objects.create_user(username=username)
    user.set_unusable_password()
    user.save(update_fields=["password"])
    return user, True


def _require_user(request):
    if not request.user.is_authenticated:
        raise ValidationError({"detail": "Sign in to use your plan."})
    return request.user


def _require_household(request, allow_guest=False):
    user, is_guest = _user_for_request(request, allow_guest=allow_guest)
    if user is None:
        return None, None, False
    return user, latest_household(user), is_guest


def _plan_task_entry(task, household, member_tasks):
    deps = list(TaskDependency.objects.filter(task=task).select_related("requires"))
    req_keys = [d.requires.key for d in deps]
    entries = []
    all_done = True
    any_todo = False
    for mt in member_tasks:
        member = mt.member
        locked = False
        locked_reason = None
        for dep in deps:
            required_done = MemberTask.objects.filter(
                member=member, task__key=dep.requires.key, state=MemberTask.State.DONE).exists()
            if not required_done:
                locked = True
                locked_reason = f"Unlocks after: {dep.requires.title}"
                break
        if mt.state != MemberTask.State.DONE:
            all_done = False
        entries.append({
            "member_id": str(member.id),
            "member_name": member.nickname,
            "member_role": member.role,
            "state": "locked" if locked else mt.state,
            "raw_state": mt.state,
            "done_at": mt.done_at.isoformat() if mt.done_at else None,
            "snoozed_until": mt.snoozed_until.isoformat() if mt.snoozed_until else None,
            "locked": locked,
            "locked_reason": locked_reason,
            "why": mt.why or task.why_reasons,
            "notice_id": str(mt.seen_notice_id) if mt.seen_notice_id else None,
        })
    notice_payload = None
    notice = ContentUpdateNotice.objects.filter(task=task).order_by("-created_at").first()
    if notice and (not member_tasks or any(mt.seen_notice_id != notice.id for mt in member_tasks)):
        notice_payload = {
            "id": str(notice.id),
            "summary": notice.summary,
            "created_at": notice.created_at.isoformat(),
        }
    if not member_tasks:
        aggregate = "none"
    elif all_done:
        aggregate = "done"
    elif all(mt.state == MemberTask.State.NOT_FOR_ME for mt in member_tasks):
        aggregate = "not_for_me"
    elif all(mt.state == MemberTask.State.SNOOZED for mt in member_tasks):
        aggregate = "snoozed"
    else:
        aggregate = "todo"
    return {
        "id": str(task.id),
        "key": task.key,
        "title": task.title,
        "summary": task.summary,
        "stage_key": task.stage.key if task.stage else None,
        "stage_title": task.stage.title if task.stage else None,
        "province": task.province or "All",
        "province_code": task.province or "All",
        "location_mode": task.location_mode,
        "design_screen": task.design_screen,
        "applies_to": task.applies_to,
        "why": task.why_reasons,
        "requires": req_keys,
        "state": aggregate,
        "done": aggregate == "done",
        "notice": notice_payload,
        "members": entries,
    }


def _plan_payload(household):
    tasks = tasks_for_province(household.province)
    mts = list(MemberTask.objects.filter(member__household=household).select_related("member", "task"))
    by_task = {}
    for mt in mts:
        by_task.setdefault(mt.task_id, []).append(mt)
    stage_order, stage_map = [], {}
    for t in tasks:
        stage = t.stage
        if not stage:
            continue
        if stage.id not in stage_map:
            stage_map[stage.id] = {
                "id": str(stage.id), "key": stage.key, "title": stage.title,
                "description": stage.description, "stream": stage.stream,
                "sort_order": stage.sort_order, "tasks": [],
            }
            stage_order.append(stage_map[stage.id])
    tasks_sorted = sorted(tasks, key=lambda t: ((t.stage.sort_order if t.stage else 0), t.sort_order))
    total_tasks = 0
    done_tasks = 0
    for t in tasks_sorted:
        if not t.stage:
            continue
        entry = _plan_task_entry(t, household, sorted(by_task.get(t.id, []), key=lambda x: x.member.created_at))
        if entry["state"] != "none":
            total_tasks += 1
            if entry["done"]:
                done_tasks += 1
        stage_map[t.stage_id]["tasks"].append(entry)
    daily_today = [e for s in stage_order for e in s["tasks"] if e["state"] == "todo" and not any(
        m["locked"] for m in e["members"])][:3]
    member_progress = []
    for member in household.members.all():
        mine = [mt for mt in mts if mt.member_id == member.id]
        done = sum(1 for mt in mine if mt.state == MemberTask.State.DONE)
        member_progress.append({
            "id": str(member.id), "name": member.nickname, "role": member.role,
            "total": len(mine), "done": done,
            "percent": round((done / len(mine)) * 100) if mine else 0,
        })
    return {
        "household": household_dict(household),
        "members": member_progress,
        "stages": stage_order,
        "today": [{"key": e["key"], "title": e["title"], "design_screen": e["design_screen"],
                   "why": e["why"]} for e in daily_today],
        "summary": {
            "total": total_tasks,
            "done": done_tasks,
            "percent": round((done_tasks / total_tasks) * 100) if total_tasks else 0,
        },
    }


def _plan_summary(household):
    payload = _plan_payload(household)
    return {
        "members": payload["members"],
        "summary": payload["summary"],
        "today": payload["today"],
    }


@api_view(["POST"])
@permission_classes([AllowAny])
def onboarding_household(request):
    """Create or update the user's household from onboarding and build the plan."""
    user, is_guest = _user_for_request(request, allow_guest=True)
    data = request.data or {}
    province_code = _resolve_province(data.get("province") or data.get("province_code") or "ON")
    household = latest_household(user) or Household.objects.create(owner=user, province=province_code)
    household.province = province_code
    if "city" in data:
        household.city = _resolve_city(province_code, data.get("city"))
    if "postal_prefix" in data or "postalPrefix" in data:
        household.postal_prefix = str(data.get("postal_prefix") or data.get("postalPrefix") or "")[:3].upper()
    if "move_stage" in data or "moveStage" in data:
        household.move_stage = _resolve_move_stage(data.get("move_stage") or data.get("moveStage"))
    if "arrival_month" in data or "arrivalMonth" in data:
        household.arrival_month = _parse_arrival_month(data.get("arrival_month") or data.get("arrivalMonth"))
    if "priorities" in data and isinstance(data.get("priorities"), list):
        household.priorities = [str(x)[:60] for x in data["priorities"][:6]]
    if "pace" in data:
        household.pace = str(data["pace"])[:10] or "step"
    household.save()

    members = data.get("members") or []
    for m in members:
        if isinstance(m, dict):
            _member_upsert(household, m)
    if data.get("prune_members") and members:
        keep_names = {str(m.get("name") or m.get("nickname") or "").strip().lower()
                      for m in members if isinstance(m, dict)}
        for existing in list(household.members.all()):
            if existing.nickname.strip().lower() not in keep_names:
                existing.delete()
    if not household.members.exists():
        HouseholdMember.objects.create(household=household, user=user, role="adult", nickname="You",
                                       relationship="self")
    generate_plan(household)

    token, _ = Token.objects.get_or_create(user=user)
    payload = {
        "household": household_dict(household),
        "plan": _plan_payload(household),
        "token": token.key,
        "created_guest": is_guest,
        "is_guest": user.email is None and not user.admin_role,
    }
    return Response(payload, status=status.HTTP_201_CREATED if household._state.adding is False else status.HTTP_200_OK)


@api_view(["GET", "PATCH"])
@permission_classes([AllowAny])
def household_api(request):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to see your household."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"household": None, "members": []})
    if request.method == "PATCH":
        data = request.data or {}
        if "province" in data or "province_code" in data:
            household.province = _resolve_province(data.get("province") or data.get("province_code"))
            household.city = _resolve_city(household.province, data.get("city") or (household.city.name if household.city else ""))
        elif "city" in data:
            household.city = _resolve_city(household.province, data.get("city"))
        for field in ("postal_prefix", "pace"):
            if field in data:
                setattr(household, field, str(data[field])[:10])
        if "move_stage" in data or "moveStage" in data:
            household.move_stage = _resolve_move_stage(data.get("move_stage") or data.get("moveStage"))
        if "arrival_month" in data or "arrivalMonth" in data:
            household.arrival_month = _parse_arrival_month(data.get("arrival_month") or data.get("arrivalMonth"))
        if "priorities" in data and isinstance(data["priorities"], list):
            household.priorities = [str(x)[:60] for x in data["priorities"][:6]]
        household.save()
        if "members" in data and isinstance(data["members"], list):
            for m in data["members"]:
                if isinstance(m, dict):
                    _member_upsert(household, m)
        diff = recalculate_plan(household, event=str(data.get("event") or "household_updated"))
        return Response({"household": household_dict(household), "diff": diff, "plan": _plan_payload(household)})
    return Response({"household": household_dict(household),
                     "plan_changes": [{
                         "id": str(c.id), "event": c.event, "added": c.added, "removed": c.removed,
                         "created_at": c.created_at.isoformat()
                     } for c in PlanChange.objects.filter(household=household).order_by("-created_at")[:10]]})


@api_view(["GET", "POST"])
@permission_classes([AllowAny])
def household_members_api(request):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to manage your household."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"detail": "Complete onboarding first."}, status=status.HTTP_400_BAD_REQUEST)
    if request.method == "GET":
        return Response(household_dict(household)["members"])
    member, created = _member_upsert(household, request.data or {})
    diff = recalculate_plan(household, event="new_member" if created else "member_updated")
    member_payload = {
        "id": str(member.id), "member_id": str(member.id), "name": member.nickname,
        "nickname": member.nickname, "role": member.role, "relationship": member.relationship,
        "age_range": member.age_range, "immigration_status": member.immigration_status,
        "flags": member.flags, "in_university_stream": member.in_university_stream,
    }
    return Response({"member": member_payload, "id": str(member.id), "member_id": str(member.id),
                     "nickname": member.nickname, "role": member.role, "diff": diff,
                     "created": created}, status=status.HTTP_201_CREATED if created else status.HTTP_200_OK)


@api_view(["GET", "PATCH", "DELETE"])
@permission_classes([AllowAny])
def household_member_detail(request, member_id):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to manage your household."}, status=status.HTTP_401_UNAUTHORIZED)
    member = HouseholdMember.objects.filter(id=member_id, household=household).first() if household else None
    if not member:
        raise NotFound("Member not found")
    if request.method == "GET":
        return Response({"id": str(member.id), "nickname": member.nickname, "name": member.nickname,
                         "role": member.role, "relationship": member.relationship, "age_range": member.age_range,
                         "immigration_status": member.immigration_status, "flags": member.flags,
                         "in_university_stream": member.in_university_stream})
    if request.method == "PATCH":
        data = request.data or {}
        _member_upsert(household, {**data, "id": str(member.id)})
        member.refresh_from_db()
        diff = recalculate_plan(household, event="member_updated")
        return Response({"id": str(member.id), "nickname": member.nickname, "role": member.role, "diff": diff})
    diff = recalculate_plan(household, event="member_removed")
    member.delete()
    return Response({"status": "removed", "diff": diff})


@api_view(["GET"])
@permission_classes([AllowAny])
def plan_view(request):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to see your plan."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"detail": "Complete onboarding first.", "household": None, "stages": [], "summary": {}},
                        status=status.HTTP_200_OK)
    return Response(_plan_payload(household))


@api_view(["POST"])
@permission_classes([AllowAny])
def task_state(request, key):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to update your plan."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"detail": "Complete onboarding first."}, status=status.HTTP_400_BAD_REQUEST)
    task = next((t for t in tasks_for_province(household.province) if t.key == key), None)
    if not task:
        task = Task.objects.filter(key=key, status=ContentStatus.PUBLISHED).first()
    if not task:
        raise NotFound("Task not found")

    new_state = str(request.data.get("state") or "todo").lower()
    valid = {c[0] for c in MemberTask.State.choices}
    if new_state not in valid:
        return Response({"detail": f"Invalid state. Use one of: {', '.join(sorted(valid))}."},
                        status=status.HTTP_400_BAD_REQUEST)

    members = household.members.all()
    member_id = request.data.get("member_id")
    member_name = request.data.get("member_name") or request.data.get("member")
    if member_id:
        members = members.filter(id=member_id)
    elif member_name:
        members = members.filter(nickname__iexact=str(member_name))
    members = list(members)
    if not members:
        return Response({"detail": "Member not found."}, status=status.HTTP_400_BAD_REQUEST)

    done_at = timezone.now()
    snoozed_until = None
    if new_state == "snoozed":
        raw = request.data.get("snoozed_until")
        if raw:
            try:
                snoozed_until = datetime.fromisoformat(str(raw).replace("Z", "+00:00"))
                if timezone.is_naive(snoozed_until):
                    snoozed_until = timezone.make_aware(snoozed_until)
            except Exception:
                snoozed_until = None
        snoozed_until = snoozed_until or (timezone.now() + timedelta(days=3))
    if request.data.get("done_at"):
        try:
            parsed = datetime.fromisoformat(str(request.data["done_at"]).replace("Z", "+00:00"))
            done_at = timezone.make_aware(parsed) if timezone.is_naive(parsed) else parsed
        except Exception:
            pass

    updated = []
    for member in members:
        mt, _ = MemberTask.objects.get_or_create(member=member, task=task,
                                                 defaults={"why": task.why_reasons})
        mt.state = new_state
        mt.done_at = done_at if new_state == "done" else None
        mt.snoozed_until = snoozed_until if new_state == "snoozed" else None
        mt.save()
        updated.append({"member_id": str(member.id), "member_name": member.nickname, "state": mt.state})
        # Dependencies unlocked: nothing else to store; computed dynamically in plan.
    return Response({"task_key": task.key, "state": new_state, "updated": updated,
                     "plan": _plan_payload(household)})


@api_view(["GET"])
@permission_classes([AllowAny])
def checklist_view(request):
    user, household, _ = _require_household(request)
    if user is None or household is None:
        return Response({"items": []})
    members = {str(m.id): m for m in household.members.all()}
    tasks = tasks_for_province(household.province)
    items = []
    for task in tasks:
        for item in task.checklist.all().order_by("sort_order"):
            ticks = list(ChecklistTick.objects.filter(member__household=household, item=item)
                         .select_related("member"))
            items.append({
                "id": str(item.id), "task_key": task.key, "task_title": task.title,
                "text": item.text, "per_person": item.per_person,
                "ticks": [{"member_id": str(t.member_id), "member_name": t.member.nickname,
                           "ticked_at": t.ticked_at.isoformat()} for t in ticks],
            })
    return Response({"items": items, "members": [{"id": str(m.id), "name": m.nickname} for m in members.values()]})


@api_view(["POST"])
@permission_classes([AllowAny])
def checklist_tick(request, item_id):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to save checklists."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"detail": "Complete onboarding first."}, status=status.HTTP_400_BAD_REQUEST)
    item = ChecklistItem.objects.filter(id=item_id).first()
    if not item:
        raise NotFound("Checklist item not found")
    ticked = bool(request.data.get("ticked", True))
    member = None
    member_id = request.data.get("member_id")
    member_name = request.data.get("member_name") or request.data.get("member")
    if member_id:
        member = household.members.filter(id=member_id).first()
    elif member_name:
        member = household.members.filter(nickname__iexact=str(member_name)).first()
    if member is None:
        member = household.members.filter(role="adult").first() or household.members.first()
    if member is None:
        return Response({"detail": "Add a household member first."}, status=status.HTTP_400_BAD_REQUEST)
    if ticked:
        tick, _ = ChecklistTick.objects.get_or_create(member=member, item=item)
    else:
        ChecklistTick.objects.filter(member=member, item=item).delete()
        tick = None
    return Response({"item_id": str(item.id), "member_id": str(member.id), "member_name": member.nickname,
                     "ticked": tick is not None})


def _reminder_dict(r):
    mt = r.member_task
    return {
        "id": str(r.id), "task_key": mt.task.key, "task_title": mt.task.title,
        "member_id": str(mt.member_id), "member_name": mt.member.nickname,
        "fire_at": r.fire_at.isoformat(), "channel": r.channel,
        "sent_at": r.sent_at.isoformat() if r.sent_at else None,
        "created_at": r.created_at.isoformat() if hasattr(r, "created_at") else None,
    }


@api_view(["GET", "POST"])
@permission_classes([AllowAny])
def reminders_api(request):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to manage reminders."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"detail": "Complete onboarding first."}, status=status.HTTP_400_BAD_REQUEST)
    if request.method == "GET":
        qs = Reminder.objects.filter(member_task__member__household=household).select_related(
            "member_task__task", "member_task__member").order_by("fire_at")
        return Response([_reminder_dict(r) for r in qs])

    data = request.data or {}
    task_key = data.get("task_key") or data.get("key")
    task = next((t for t in tasks_for_province(household.province) if t.key == task_key), None)
    if not task and data.get("task_id"):
        task = Task.objects.filter(id=data["task_id"]).first()
    if not task:
        return Response({"detail": "task_key is required."}, status=status.HTTP_400_BAD_REQUEST)
    fire_at_raw = data.get("fire_at") or data.get("date")
    fire_at = timezone.now() + timedelta(days=1)
    if fire_at_raw:
        try:
            parsed = datetime.fromisoformat(str(fire_at_raw).replace("Z", "+00:00"))
            fire_at = timezone.make_aware(parsed) if timezone.is_naive(parsed) else parsed
        except Exception:
            try:
                d = datetime.strptime(str(fire_at_raw)[:10], "%Y-%m-%d").date()
                fire_at = timezone.make_aware(datetime(d.year, d.month, d.day, 9, 0))
            except Exception:
                pass
    member = None
    if data.get("member_id"):
        member = household.members.filter(id=data["member_id"]).first()
    if member is None and (data.get("member_name") or data.get("member")):
        member = household.members.filter(nickname__iexact=str(data.get("member_name") or data.get("member"))).first()
    if member is None:
        member = household.members.filter(role="adult").first() or household.members.first()
    if member is None:
        return Response({"detail": "Add a household member first."}, status=status.HTTP_400_BAD_REQUEST)
    mt, _ = MemberTask.objects.get_or_create(member=member, task=task, defaults={"why": task.why_reasons})
    reminder = Reminder.objects.create(member_task=mt, fire_at=fire_at,
                                       channel=str(data.get("channel") or "push")[:10])
    return Response(_reminder_dict(reminder), status=status.HTTP_201_CREATED)


@api_view(["PATCH", "DELETE"])
@permission_classes([AllowAny])
def reminder_detail(request, reminder_id):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to manage reminders."}, status=status.HTTP_401_UNAUTHORIZED)
    reminder = Reminder.objects.filter(id=reminder_id, member_task__member__household=household).first()
    if not reminder:
        raise NotFound("Reminder not found")
    if request.method == "DELETE":
        reminder.delete()
        return Response({"status": "deleted"})
    data = request.data or {}
    if data.get("fire_at"):
        try:
            parsed = datetime.fromisoformat(str(data["fire_at"]).replace("Z", "+00:00"))
            reminder.fire_at = timezone.make_aware(parsed) if timezone.is_naive(parsed) else parsed
        except Exception:
            pass
    if data.get("channel"):
        reminder.channel = str(data["channel"])[:10]
    reminder.save()
    return Response(_reminder_dict(reminder))


SAVED_MODELS = {
    "place": Place, "explore": Place, "service": Place,
    "event": Event, "pass": FreePass, "freepass": FreePass, "offer": Offer,
}


def _saved_dict(s):
    obj = s.item
    if obj is None:
        return None
    item_type = "place" if isinstance(obj, Place) else (
        "event" if isinstance(obj, Event) else ("pass" if isinstance(obj, FreePass) else "offer"))
    title = getattr(obj, "title", None) or getattr(obj, "name", "")
    subtitle = ""
    if item_type == "place":
        subtitle = obj.category.title if obj.category else ""
    elif item_type == "event":
        subtitle = obj.when_text or ""
    elif item_type == "offer":
        subtitle = obj.partner.name if obj.partner else ""
    return {
        "id": str(s.id), "saved_id": str(s.id), "type": item_type, "item_id": str(s.item_id),
        "key": obj.key, "title": title, "subtitle": subtitle,
    }


@api_view(["GET", "POST"])
@permission_classes([AllowAny])
def saved_api(request):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to save items."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"detail": "Complete onboarding first."}, status=status.HTTP_400_BAD_REQUEST)
    if request.method == "GET":
        return Response([d for d in (_saved_dict(s) for s in
                                     SavedItem.objects.filter(household=household).select_related("item_ct")) if d])
    data = request.data or {}
    item_type = str(data.get("item_type") or data.get("type") or "").lower()
    model = SAVED_MODELS.get(item_type)
    if not model:
        return Response({"detail": "item_type must be place, event, pass, or offer."},
                        status=status.HTTP_400_BAD_REQUEST)
    obj = None
    if data.get("item_id"):
        obj = model.objects.filter(id=data["item_id"]).first()
    if obj is None and data.get("key"):
        obj = model.objects.filter(key=data["key"]).first()
    if obj is None:
        raise NotFound("Item not found")
    if getattr(obj, "status", None) != ContentStatus.PUBLISHED:
        raise NotFound("Item is not published")
    from django.contrib.contenttypes.models import ContentType
    ct = ContentType.objects.get_for_model(model)
    saved, created = SavedItem.objects.get_or_create(household=household, item_ct=ct, item_id=obj.id)
    return Response(_saved_dict(saved), status=status.HTTP_201_CREATED if created else status.HTTP_200_OK)


@api_view(["DELETE"])
@permission_classes([AllowAny])
def saved_detail(request, saved_id):
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to manage saved items."}, status=status.HTTP_401_UNAUTHORIZED)
    saved = SavedItem.objects.filter(id=saved_id, household=household).first() if household else None
    if not saved:
        raise NotFound("Saved item not found")
    saved.delete()
    return Response({"status": "removed"})


@api_view(["POST"])
@permission_classes([AllowAny])
def recalculate_api(request):
    """Life event -> rerun rules and return the added / removed diff."""
    user, household, _ = _require_household(request)
    if user is None:
        return Response({"detail": "Sign in to update your plan."}, status=status.HTTP_401_UNAUTHORIZED)
    if household is None:
        return Response({"detail": "Complete onboarding first."}, status=status.HTTP_400_BAD_REQUEST)
    data = request.data or {}
    event = str(data.get("event") or "stage_update")[:40]
    if data.get("province") or data.get("province_code"):
        household.province = _resolve_province(data.get("province") or data.get("province_code"))
    if data.get("city") is not None:
        household.city = _resolve_city(household.province, data.get("city"))
    if data.get("move_stage") or data.get("moveStage"):
        household.move_stage = _resolve_move_stage(data.get("move_stage") or data.get("moveStage"))
    if data.get("arrival_month") or data.get("arrivalMonth"):
        household.arrival_month = _parse_arrival_month(data.get("arrival_month") or data.get("arrivalMonth"))
    if isinstance(data.get("priorities"), list):
        household.priorities = [str(x)[:60] for x in data["priorities"][:6]]
    household.save()
    if isinstance(data.get("member"), dict):
        _member_upsert(household, data["member"])
    if isinstance(data.get("new_member"), dict):
        _member_upsert(household, data["new_member"])
    diff = recalculate_plan(household, event=event)
    return Response({"diff": diff, "household": household_dict(household), "plan": _plan_payload(household)})


@api_view(["GET"])
@permission_classes([AllowAny])
def plan_changes(request):
    user, household, _ = _require_household(request)
    if user is None or household is None:
        return Response([])
    changes = PlanChange.objects.filter(household=household).order_by("-created_at")[:25]
    return Response([{"id": str(c.id), "event": c.event, "added": c.added, "removed": c.removed,
                      "created_at": c.created_at.isoformat()} for c in changes])


def _export_payload(user, household):
    data = {
        "exported_at": timezone.now().isoformat(),
        "profile": {"email": user.email, "first_name": user.first_name, "last_name": user.last_name},
        "consents": [{"kind": c.kind, "granted": c.granted, "created_at": c.created_at.isoformat()}
                     for c in user.consents.order_by("created_at")],
        "household": household_dict(household) if household else None,
    }
    if household:
        data["plan"] = _plan_payload(household)
        data["saved"] = [d for d in (_saved_dict(s) for s in SavedItem.objects.filter(household=household)
                                     .select_related("item_ct")) if d]
        data["reminders"] = [_reminder_dict(r) for r in Reminder.objects.filter(
            member_task__member__household=household).select_related("member_task__task", "member_task__member")]
        data["plan_changes"] = [{"event": c.event, "added": c.added, "removed": c.removed,
                                 "created_at": c.created_at.isoformat()}
                                for c in PlanChange.objects.filter(household=household).order_by("created_at")]
    return data


@api_view(["GET", "POST"])
@permission_classes([IsAuthenticated])
def account_export(request):
    if request.method == "GET":
        jobs = ExportJob.objects.filter(user=request.user).order_by("-created_at")[:5]
        return Response([{"id": str(j.id), "status": j.status, "created_at": j.created_at.isoformat()}
                         for j in jobs])
    household = latest_household(request.user)
    payload = _export_payload(request.user, household)
    job = ExportJob.objects.create(user=request.user, status="done", file_url="inline://json")
    return Response({"id": str(job.id), "status": job.status, "format": "json",
                     "formats": ["json", "pdf"], "pdf_endpoint": "/api/v1/account/export/pdf/",
                     "created_at": job.created_at.isoformat(), "data": payload})


@api_view(["GET", "POST"])
@permission_classes([IsAuthenticated])
def account_export_pdf(request):
    """Readable PDF export of the user's data (plus JSON endpoints remain available)."""
    household = latest_household(request.user)
    payload = _export_payload(request.user, household)
    pdf_bytes = build_export_pdf(payload)
    ExportJob.objects.create(user=request.user, status="done", file_url="inline://pdf")
    response = HttpResponse(pdf_bytes, content_type="application/pdf")
    response["Content-Disposition"] = 'attachment; filename="settle-data-export.pdf"'
    response["Content-Length"] = str(len(pdf_bytes))
    return response


@api_view(["POST"])
@permission_classes([AllowAny])
def plan_notice_seen(request, notice_id):
    user, household, _ = _require_household(request)
    if user is None or household is None:
        return Response({"detail": "Sign in to update notices."}, status=status.HTTP_401_UNAUTHORIZED)
    notice = ContentUpdateNotice.objects.filter(id=notice_id).first()
    if not notice:
        raise NotFound("Notice not found")
    MemberTask.objects.filter(member__household=household, task=notice.task).update(seen_notice=notice)
    return Response({"status": "seen", "notice_id": str(notice.id)})


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def account_pause(request):
    paused = bool(request.data.get("paused", True))
    request.user.paused = paused
    request.user.save(update_fields=["paused"])
    if paused:
        Reminder.objects.filter(member_task__member__household__owner=request.user, sent_at__isnull=True).delete()
    return Response({"paused": request.user.paused})


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def account_delete(request):
    user = request.user
    user_hash = hashlib.sha256(f"{user.id}:{user.email or ''}".encode()).hexdigest()
    steps = []
    try:
        # Purge all household + plan data (cascade removes members, tasks, ticks, reminders, saved, changes)
        Household.objects.filter(owner=user).delete()
        steps.append("households")
        AuthIdentity.objects.filter(user=user).delete()
        steps.append("identities")
        Device.objects.filter(user=user).delete()
        steps.append("devices")
        Token.objects.filter(user=user).delete()
        steps.append("sessions")
        user.email = None
        user.username = f"deleted_{user_hash[:12]}"
        user.first_name = ""
        user.last_name = ""
        user.admin_role = ""
        user.is_active = False
        user.is_staff = False
        user.deleted_at = timezone.now()
        user.set_unusable_password()
        user.save()
        steps.append("profile")
        try:
            AuditLog.objects.create(
                admin=None,
                entity_type="user",
                entity_id=user.id,
                action="delete",
                before=None,
                after={"user_hash": user_hash, "steps": steps},
            )
        except Exception:
            pass
        job = DeletionJob.objects.create(user_hash=user_hash, status="done", steps_done=steps)
        return Response({"status": "deleted", "job_id": str(job.id), "steps_done": steps})
    except Exception as exc:
        DeletionJob.objects.create(user_hash=user_hash, status="failed", steps_done=steps)
        return Response({"detail": "Account deletion failed. Please try again.", "error": str(exc)},
                        status=status.HTTP_500_INTERNAL_SERVER_ERROR)
