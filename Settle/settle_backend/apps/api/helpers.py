"""Shared helpers for serializing content and guarding dashboard endpoints."""
from datetime import datetime, date
from django.contrib.contenttypes.models import ContentType
from rest_framework.permissions import BasePermission

from apps.accounts.models import User
from apps.content.models import ContentBlock
from apps.households.models import Household
from apps.ops.models import AuditLog


def blocks_for(owner, published_only=True):
    qs = ContentBlock.objects.filter(owner_ct=ContentType.objects.get_for_model(owner), owner_id=owner.pk)
    if published_only:
        qs = qs.filter(status="published")
    qs = qs.select_related("block_type").order_by("sort_order")
    return [{
        "id": str(b.id),
        "type": b.block_type_id,
        "data": b.data,
        "sort_order": b.sort_order,
        "status": b.status,
    } for b in qs]


def source_dict(source):
    if not source:
        return None
    return {
        "id": str(source.id),
        "key": source.key,
        "publisher": source.publisher,
        "title": source.title,
        "url": source.url,
        "last_verified": source.last_verified,
    }


def user_dict(user):
    return {
        "id": str(user.id),
        "email": user.email,
        "username": user.username,
        "first_name": user.first_name,
        "last_name": user.last_name,
        "admin_role": user.admin_role,
        "is_staff": user.is_staff,
        "is_superuser": user.is_superuser,
        "paused": user.paused,
        "date_joined": user.date_joined.isoformat() if user.date_joined else None,
    }


def household_dict(household, include_members=True):
    if not household:
        return None
    out = {
        "id": str(household.id),
        "owner_id": str(household.owner_id),
        "province": household.province,
        "city": household.city.name if household.city else "",
        "city_id": household.city_id,
        "postal_prefix": household.postal_prefix,
        "move_stage": household.move_stage,
        "arrival_month": household.arrival_month.isoformat() if household.arrival_month else None,
        "priorities": household.priorities,
        "pace": household.pace,
        "created_at": household.created_at.isoformat() if household.created_at else None,
    }
    if include_members:
        out["members"] = [{
            "id": str(m.id),
            "user_id": str(m.user_id) if m.user_id else None,
            "role": m.role,
            "nickname": m.nickname,
            "relationship": m.relationship,
            "age_range": m.age_range,
            "immigration_status": m.immigration_status,
            "flags": m.flags,
            "in_university_stream": m.in_university_stream,
        } for m in household.members.all().order_by("created_at")]
    return out


def latest_household(user):
    if not user or not getattr(user, "is_authenticated", False):
        return None
    return Household.objects.filter(owner=user).order_by("-created_at").prefetch_related("members").first()


def log_admin(request, entity_type, entity_id, action, before=None, after=None):
    """Write an audit trail entry for a dashboard mutation."""
    user = getattr(request, "user", None)
    if not user or not user.is_authenticated:
        return
    try:
        AuditLog.objects.create(
            admin=user,
            entity_type=entity_type,
            entity_id=entity_id,
            action=action,
            before=before,
            after=after,
        )
    except Exception:
        pass


class IsDashboardAdmin(BasePermission):
    """Dashboard access with server-side role limits.

    - super_admin: everything
    - editor: content CRUD + reports; no staff/user management
    - reviewer: read-only dashboard + report status updates
    """

    message = "Admin sign-in required."

    def has_permission(self, request, view):
        user = request.user
        if not user or not user.is_authenticated or not user.is_active:
            self.message = "Admin sign-in required."
            return False
        role = getattr(user, "admin_role", "")
        if not role:
            self.message = "Admin role required."
            return False
        if role == "super_admin":
            return True
        path = request.path or ""
        method = (request.method or "GET").upper()
        if role == "editor":
            if path.startswith("/api/v1/users"):
                self.message = "Only super admins can manage users."
                return False
            return True
        if role == "reviewer":
            if method in ("GET", "HEAD", "OPTIONS"):
                return True
            if path.startswith("/api/v1/ops/reports/") and path.endswith("/status/") and method == "POST":
                return True
            self.message = "Reviewer role is read-only except report status."
            return False
        self.message = "Unknown admin role."
        return False


def parse_date(value):
    if not value:
        return None
    try:
        return datetime.fromisoformat(str(value).replace("Z", "+00:00")).date()
    except Exception:
        try:
            return datetime.strptime(str(value)[:10], "%Y-%m-%d").date()
        except Exception:
            return None


def tr_value(entity_type, entity_id, field, default, lang):
    """Return translated value for (entity, field, lang) or fallback default."""
    if not lang or str(lang).lower() in ("en", "en-us", "en-ca") or default in (None, ""):
        return default
    try:
        from apps.core.models import Translation
        val = Translation.objects.filter(
            entity_type=entity_type, entity_id=entity_id, field=field, lang=str(lang).lower()[:5]
        ).values_list("value", flat=True).first()
        return val if val not in (None, "") else default
    except Exception:
        return default
