"""Public (mobile app) content APIs: explore, nearby, pathways, guides, search."""
from math import asin, cos, radians, sin, sqrt

from django.db.models import Q
from django.utils import timezone
from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.exceptions import NotFound

from apps.content.models import Guide, Stage, Task
from apps.core.models import ContentStatus, Translation
from apps.layout.models import LayoutSection, Screen
from apps.ops.models import ContentReport
from apps.partners.models import Offer, OfferClick
from apps.pathways.models import Pathway
from apps.places.models import Event, FreePass, Place
from apps.planner.rules import tasks_for_province
from .helpers import blocks_for, source_dict, tr_value

PUBLISHED = ContentStatus.PUBLISHED


def _km(a_lat, a_lng, b_lat, b_lng):
    dlat, dlng = radians(b_lat - a_lat), radians(b_lng - a_lng)
    h = sin(dlat / 2) ** 2 + cos(radians(a_lat)) * cos(radians(b_lat)) * sin(dlng / 2) ** 2
    return 2 * 6371 * asin(sqrt(h))


def place_dict(place, with_blocks=True):
    out = {
        "id": str(place.id),
        "key": place.key,
        "kind": place.kind,
        "name": place.name,
        "category": place.category.title if place.category else "",
        "category_key": place.category.key if place.category else "",
        "city": place.city.name if place.city else "",
        "address": place.address,
        "lat": place.lat,
        "lng": place.lng,
        "coord_verified": place.coord_verified,
        "phone": place.phone,
        "website": place.website,
        "hours": place.hours,
        "details": place.details,
        "source": source_dict(place.source),
    }
    if with_blocks:
        out["blocks"] = blocks_for(place)
    return out


def event_dict(event, with_blocks=True):
    out = {
        "id": str(event.id),
        "key": event.key,
        "title": event.title,
        "when_text": event.when_text,
        "starts_at": event.starts_at.isoformat() if event.starts_at else None,
        "ends_at": event.ends_at.isoformat() if event.ends_at else None,
        "cost": event.cost,
        "city": event.city.name if event.city else "",
        "place_id": str(event.place_id) if event.place_id else None,
        "place": event.place.name if event.place else None,
        "lat": event.place.lat if event.place else None,
        "lng": event.place.lng if event.place else None,
        "details": event.details,
        "source": source_dict(event.source),
    }
    if with_blocks:
        out["blocks"] = blocks_for(event)
    return out


def pass_dict(item, with_blocks=True):
    out = {
        "id": str(item.id),
        "key": item.key,
        "title": item.title,
        "city": item.city.name if item.city else "",
        "source": source_dict(item.source),
    }
    if with_blocks:
        out["blocks"] = blocks_for(item)
    return out


def offer_dict(offer, with_blocks=True):
    out = {
        "id": str(offer.id),
        "key": offer.key,
        "title": offer.title,
        "partner": offer.partner.name if offer.partner else "",
        "partner_active": bool(offer.partner and offer.partner.active),
        "category": offer.category,
        "city": offer.city.name if offer.city else "All",
        "code": offer.code,
        "link": offer.link,
        "ends_at": offer.ends_at.isoformat() if offer.ends_at else None,
        "source": source_dict(None),
    }
    if with_blocks:
        out["blocks"] = blocks_for(offer)
    return out


@api_view(["GET"])
@permission_classes([AllowAny])
def explore(request):
    """Everything the Explore tab needs, published rows only."""
    places = [place_dict(p) for p in Place.objects.filter(status=PUBLISHED, kind__in=["explore", "community"])
              .select_related("category", "city", "source").order_by("name")]
    events = [event_dict(e) for e in Event.objects.filter(status=PUBLISHED)
              .select_related("city", "place", "source").order_by("starts_at", "title")]
    passes = [pass_dict(p) for p in FreePass.objects.filter(status=PUBLISHED)
              .select_related("city", "source").order_by("title")]
    offers = [offer_dict(o) for o in Offer.objects.filter(status=PUBLISHED, partner__active=True)
              .select_related("partner", "city").order_by("title")]
    return Response({"places": places, "events": events, "passes": passes, "offers": offers})


@api_view(["GET"])
@permission_classes([AllowAny])
def explore_places(request):
    qs = Place.objects.filter(status=PUBLISHED, kind__in=["explore", "community"]).select_related(
        "category", "city", "source").order_by("name")
    q = (request.query_params.get("q") or "").strip()
    city = (request.query_params.get("city") or "").strip()
    category = (request.query_params.get("category") or "").strip()
    if q:
        qs = qs.filter(Q(name__icontains=q) | Q(address__icontains=q))
    if city:
        qs = qs.filter(city__name__iexact=city)
    if category:
        qs = qs.filter(category__key=category)
    return Response([place_dict(p) for p in qs])


@api_view(["GET"])
@permission_classes([AllowAny])
def explore_events(request):
    qs = Event.objects.filter(status=PUBLISHED).select_related("city", "place", "source").order_by("starts_at", "title")
    q = (request.query_params.get("q") or "").strip()
    city = (request.query_params.get("city") or "").strip()
    if q:
        qs = qs.filter(Q(title__icontains=q) | Q(when_text__icontains=q))
    if city:
        qs = qs.filter(city__name__iexact=city)
    return Response([event_dict(e) for e in qs])


@api_view(["GET"])
@permission_classes([AllowAny])
def explore_passes(request):
    qs = FreePass.objects.filter(status=PUBLISHED).select_related("city", "source").order_by("title")
    return Response([pass_dict(p) for p in qs])


@api_view(["GET"])
@permission_classes([AllowAny])
def explore_offers(request):
    qs = Offer.objects.filter(status=PUBLISHED, partner__active=True).select_related("partner", "city").order_by("title")
    return Response([offer_dict(o) for o in qs])


@api_view(["GET"])
@permission_classes([AllowAny])
def places_nearby(request):
    """Nearby service offices. The phone sends a rough location; we never store it."""
    qs = Place.objects.filter(status=PUBLISHED, kind__in=["service", "community"]).select_related(
        "category", "city", "source").order_by("name")
    category = (request.query_params.get("category") or "").strip()
    q = (request.query_params.get("q") or "").strip()
    if category:
        qs = qs.filter(category__key=category)
    if q:
        qs = qs.filter(Q(name__icontains=q) | Q(address__icontains=q))

    lat = request.query_params.get("lat")
    lng = request.query_params.get("lng")
    origin = None
    try:
        if lat is not None and lng is not None:
            origin = (float(lat), float(lng))
    except (TypeError, ValueError):
        origin = None

    items = []
    for p in qs:
        item = place_dict(p, with_blocks=False)
        if origin and p.lat is not None and p.lng is not None:
            item["km"] = round(_km(origin[0], origin[1], p.lat, p.lng), 1)
        else:
            item["km"] = None
        items.append(item)
    if origin:
        items.sort(key=lambda x: (x["km"] is None, x["km"] if x["km"] is not None else 99999))
    try:
        limit = min(max(int(request.query_params.get("limit", 25)), 1), 100)
    except ValueError:
        limit = 25
    return Response(items[:limit])


@api_view(["GET"])
@permission_classes([AllowAny])
def public_pathways(request):
    lang = request.query_params.get("lang") or ""
    qs = Pathway.objects.filter(status=PUBLISHED).select_related("profession", "regulator", "source").order_by(
        "profession__title")
    out = []
    for p in qs:
        out.append({
            "id": str(p.id),
            "key": p.profession.key,
            "slug": p.profession.key,
            "profession": tr_value("profession", p.profession_id, "title", p.profession.title, lang),
            "title": tr_value("profession", p.profession_id, "title", p.profession.title, lang),
            "noc_code": p.profession.noc_code,
            "category": p.profession.category,
            "province": p.province,
            "province_code": p.province,
            "regulated": p.regulated,
            "regulator": p.regulator.name if p.regulator else None,
            "needs_confirm": p.needs_confirm,
            "source": source_dict(p.source),
        })
    return Response(out)


@api_view(["GET"])
@permission_classes([AllowAny])
def public_pathway_detail(request, key):
    lang = request.query_params.get("lang") or ""
    p = Pathway.objects.filter(status=PUBLISHED, profession__key=key).select_related(
        "profession", "regulator", "source").first()
    if not p:
        raise NotFound("Pathway not found")
    return Response({
        "id": str(p.id),
        "key": p.profession.key,
        "profession": tr_value("profession", p.profession_id, "title", p.profession.title, lang),
        "title": tr_value("profession", p.profession_id, "title", p.profession.title, lang),
        "noc_code": p.profession.noc_code,
        "category": p.profession.category,
        "province": p.province,
        "regulated": p.regulated,
        "regulator": p.regulator.name if p.regulator else None,
        "needs_confirm": p.needs_confirm,
        "source": source_dict(p.source),
        "blocks": blocks_for(p),
    })


@api_view(["GET"])
@permission_classes([AllowAny])
def public_guides(request):
    lang = request.query_params.get("lang") or ""
    qs = Guide.objects.filter(status=PUBLISHED).order_by("title")
    return Response([{"id": str(g.id), "key": g.key, "title": tr_value("guide", g.id, "title", g.title, lang),
                      "design_screen": g.design_screen, "stage": g.stage.key if g.stage else None} for g in qs])


@api_view(["GET"])
@permission_classes([AllowAny])
def public_guide_detail(request, key):
    lang = request.query_params.get("lang") or ""
    g = Guide.objects.filter(status=PUBLISHED, key=key).select_related("stage").first()
    if not g:
        raise NotFound("Guide not found")
    return Response({
        "id": str(g.id),
        "key": g.key,
        "title": tr_value("guide", g.id, "title", g.title, lang),
        "design_screen": g.design_screen,
        "blocks": blocks_for(g),
    })


@api_view(["GET"])
@permission_classes([AllowAny])
def public_stages(request):
    """Published stages with tasks (journey structure)."""
    province = (request.query_params.get("province") or "ON").upper()
    tasks = tasks_for_province(province)
    out = []
    for s in Stage.objects.filter(status=PUBLISHED).order_by("sort_order"):
        ts = sorted((t for t in tasks if t.stage_id == s.id), key=lambda t: t.sort_order)
        out.append({
            "id": str(s.id), "key": s.key, "title": s.title, "description": s.description,
            "stream": s.stream, "sort_order": s.sort_order,
            "tasks": [{"id": str(t.id), "key": t.key, "title": t.title, "summary": t.summary,
                       "design_screen": t.design_screen, "location_mode": t.location_mode,
                       "applies_to": t.applies_to, "sort_order": t.sort_order} for t in ts],
        })
    return Response(out)


@api_view(["GET"])
@permission_classes([AllowAny])
def search(request):
    """Search published tasks, places, events, guides, pathways and offers. No profile data is used."""
    q = (request.query_params.get("q") or "").strip()
    if not q:
        return Response({"query": q, "results": [], "tasks": [], "places": [], "events": [], "guides": [],
                         "pathways": [], "offers": []})
    tasks = tasks_for_province((request.query_params.get("province") or "ON").upper())
    task_hits = [t for t in tasks if q.lower() in f"{t.title} {t.summary} {t.key}".lower()][:20]
    place_hits = list(Place.objects.filter(status=PUBLISHED).filter(
        Q(name__icontains=q) | Q(address__icontains=q)).select_related("category", "city")[:20])
    event_hits = list(Event.objects.filter(status=PUBLISHED).filter(
        Q(title__icontains=q) | Q(when_text__icontains=q))[:15])
    guide_hits = list(Guide.objects.filter(status=PUBLISHED, title__icontains=q)[:15])
    pathway_hits = list(Pathway.objects.filter(status=PUBLISHED).filter(
        Q(profession__title__icontains=q) | Q(regulator__name__icontains=q) | Q(profession__noc_code__icontains=q)
    ).select_related("profession", "regulator")[:20])
    offer_hits = list(Offer.objects.filter(status=PUBLISHED, partner__active=True).filter(
        Q(title__icontains=q) | Q(category__icontains=q))[:15])

    results = []
    for t in task_hits:
        results.append({"type": "task", "key": t.key, "id": str(t.id), "title": t.title,
                        "subtitle": t.summary or (t.stage.title if t.stage else ""),
                        "route": t.design_screen or t.key})
    for p in place_hits:
        results.append({"type": "place", "key": p.key, "id": str(p.id), "title": p.name,
                        "subtitle": ", ".join(x for x in [p.category.title if p.category else "",
                                                           p.city.name if p.city else ""] if x),
                        "route": p.key})
    for e in event_hits:
        results.append({"type": "event", "key": e.key, "id": str(e.id), "title": e.title,
                        "subtitle": e.when_text, "route": e.key})
    for g in guide_hits:
        results.append({"type": "guide", "key": g.key, "id": str(g.id), "title": g.title,
                        "subtitle": "Guide", "route": g.key})
    for p in pathway_hits:
        results.append({"type": "pathway", "key": p.profession.key, "id": str(p.id),
                        "title": p.profession.title,
                        "subtitle": p.regulator.name if p.regulator else ("Regulated" if p.regulated else "No licence"),
                        "route": p.profession.key})
    for o in offer_hits:
        results.append({"type": "offer", "key": o.key, "id": str(o.id), "title": o.title,
                        "subtitle": o.partner.name if o.partner else "Sponsored", "route": o.key})

    return Response({
        "query": q,
        "results": results,
        "tasks": [{"id": str(t.id), "key": t.key, "title": t.title, "summary": t.summary,
                   "design_screen": t.design_screen, "stage": t.stage.key if t.stage else None} for t in task_hits],
        "places": [place_dict(p, with_blocks=False) for p in place_hits],
        "events": [event_dict(e, with_blocks=False) for e in event_hits],
        "guides": [{"id": str(g.id), "key": g.key, "title": g.title} for g in guide_hits],
        "pathways": [{"id": str(p.id), "key": p.profession.key, "title": p.profession.title,
                      "regulator": p.regulator.name if p.regulator else None} for p in pathway_hits],
        "offers": [offer_dict(o, with_blocks=False) for o in offer_hits],
    })


@api_view(["POST"])
@permission_classes([AllowAny])
def task_report(request, key):
    """'Report outdated info' -> a ContentReport for the dashboard review queue."""
    task = Task.objects.filter(key=key).order_by("-id").first()
    if not task:
        raise NotFound("Task not found")
    note = str(request.data.get("note") or "").strip()[:2000]
    reason = str(request.data.get("reason") or "").strip()[:120]
    full_note = f"{reason}: {note}".strip(": ").strip()
    report = ContentReport.objects.create(
        user=request.user if request.user.is_authenticated else None,
        note=full_note or "Reported outdated content",
    )
    return Response({"id": str(report.id), "status": report.status}, status=status.HTTP_201_CREATED)


@api_view(["GET"])
@permission_classes([AllowAny])
def screen_layout(request, key):
    screen = Screen.objects.filter(key=key).first()
    if not screen:
        raise NotFound("Screen not found")
    sections = []
    for sec in LayoutSection.objects.filter(screen=screen, status=PUBLISHED).order_by("sort_order"):
        items = []
        if sec.collection_id:
            for ci in sec.collection.items.all().order_by("sort_order"):
                obj = ci.item
                if obj is None or getattr(obj, "status", PUBLISHED) != PUBLISHED:
                    continue
                items.append({"id": str(ci.item_id), "type": obj.__class__.__name__.lower(),
                              "title": getattr(obj, "title", getattr(obj, "name", ""))})
        sections.append({
            "id": str(sec.id),
            "title": sec.title,
            "section_type": sec.section_type,
            "sort_order": sec.sort_order,
            "query": sec.query,
            "rule": sec.rule,
            "items": items,
        })
    return Response({"id": screen.id, "key": screen.key, "title": screen.title, "sections": sections})


@api_view(["GET"])
@permission_classes([AllowAny])
def content_version(request):
    """A tiny fingerprint clients can poll to know when to refresh cached content."""
    latest = []
    for model in (Task, Place, Event, FreePass, Offer, Pathway, Guide, LayoutSection):
        ts = model.objects.order_by("-updated_at").values_list("updated_at", flat=True).first() \
            if hasattr(model, "updated_at") else None
        if ts:
            latest.append(ts.isoformat())
    return Response({"version": max(latest) if latest else "empty",
                     "checked_at": timezone.now().isoformat()})


@api_view(["GET"])
@permission_classes([AllowAny])
def public_translations(request):
    """Public translations bundle for a language (e.g. ?lang=fr). Falls back to English client-side."""
    lang = str(request.query_params.get("lang") or "en").lower()[:5]
    if lang == "en":
        return Response({"lang": lang, "translations": []})
    qs = Translation.objects.filter(lang=lang).order_by("entity_type", "entity_id")
    if request.query_params.get("updated_since"):
        qs = qs.filter(updated_at__gte=request.query_params["updated_since"])
    return Response({"lang": lang, "translations": [
        {"entity_type": t.entity_type, "entity_id": str(t.entity_id), "field": t.field, "value": t.value}
        for t in qs[:2000]
    ]})


@api_view(["POST"])
@permission_classes([AllowAny])
def offer_click(request, key):
    """Aggregate click counter for a published sponsored offer; stores no personal data."""
    offer = Offer.objects.filter(key=key, status=PUBLISHED, partner__active=True).first()
    if not offer:
        raise NotFound("Offer not found")
    OfferClick.objects.create(offer=offer)
    return Response({"status": "ok", "clicks": offer.clicks.count()})
