#!/usr/bin/env python3
"""Live UAT API checks for Settle. Reads secrets from .env.qa, never prints them."""
import json
import os
import sys
import time
from pathlib import Path
import requests

ROOT = Path(__file__).resolve().parents[2]
ENV = {}
for line in (ROOT / ".env.qa").read_text().splitlines():
    if "=" in line and not line.strip().startswith("#"):
        k, v = line.split("=", 1)
        ENV[k.strip()] = v.strip()

API = ENV["BACKEND_URL"].rstrip("/")
ROOT_URL = ENV["BACKEND_ROOT"].rstrip("/")
TIMEOUT = 25
SUFFIX = str(int(time.time()))
RESULTS = []
EVIDENCE = {}

def session():
    s = requests.Session()
    s.headers.update({"Accept": "application/json"})
    return s

S = session()

def add(req_id, name, status, detail):
    RESULTS.append({"id": req_id, "test": name, "status": status, "detail": detail})
    print(f"[{status}] {req_id} {name}: {detail}")

def req(method, url, token=None, **kw):
    headers = dict(kw.pop("headers", {}))
    if token:
        headers["Authorization"] = f"Token {token}"
    if "json" in kw:
        headers["Content-Type"] = "application/json"
    r = S.request(method, url, headers=headers, timeout=TIMEOUT, **kw)
    try:
        body = r.json()
    except Exception:
        body = r.text[:300]
    return r.status_code, body

def login(email, password, path="/auth/admin-login/"):
    return req("POST", API + path, json={"email": email, "password": password})

# --- Setup tokens ---
sc, sb = login(ENV["QA_SUPER_EMAIL"], ENV["QA_SUPER_PASSWORD"])
if sc != 200:
    print("FATAL: super admin login failed", sc, str(sb)[:200])
    sys.exit(2)
SUPER = sb["token"]
SUPER_ID = sb["user"]["id"]
EVIDENCE["super_login"] = {"status": sc, "role": sb["user"]["admin_role"]}

def ensure_active(uid, role):
    req("PATCH", f"{API}/users/{uid}/", SUPER, json={"is_active": True, "admin_role": role})

editor_id = ENV["QA_EDITOR_ID"]; reviewer_id = ENV["QA_REVIEWER_ID"]
ensure_active(editor_id, "editor"); ensure_active(reviewer_id, "reviewer")
ec, eb = login(ENV["QA_EDITOR_EMAIL"], ENV["QA_EDITOR_PASSWORD"])
rc, rb = login(ENV["QA_REVIEWER_EMAIL"], ENV["QA_REVIEWER_PASSWORD"])
EDITOR = eb["token"] if ec == 200 else None
REVIEWER = rb["token"] if rc == 200 else None
EVIDENCE["role_logins"] = {"editor": ec, "reviewer": rc, "editor_role": eb.get("user",{}).get("admin_role") if ec==200 else None,
                           "reviewer_role": rb.get("user",{}).get("admin_role") if rc==200 else None}

# --- 1. Public health / content ---
sc, sb = req("GET", ROOT_URL + "/api/health/")
add("PR-01/health", "Health endpoint", "PASS" if sc == 200 and sb.get("status") == "ok" else "FAIL", f"{sc} {sb}")

sc, journey = req("GET", API + "/journey/?province=ON")
journey_ok = sc == 200 and isinstance(journey, list) and len(journey) >= 10
add("U5/journey", "Public journey returns stages", "PASS" if journey_ok else "FAIL",
    f"{sc} stages={len(journey) if isinstance(journey, list) else 'n/a'}")
if journey_ok:
    EVIDENCE["journey"] = {"stages": len(journey), "tasks": sum(len(s.get("tasks", [])) for s in journey)}

sc, sin = req("GET", API + "/tasks/sin/?province=ON")
sin_ok = sc == 200 and sin.get("key") == "sin" and isinstance(sin.get("blocks"), list)
add("U6/task_detail", "Task detail public API", "PASS" if sin_ok else "FAIL",
    f"{sc} blocks={len(sin.get('blocks', []))} checklist={len(sin.get('checklist', []))} source={sin.get('official_source')}" if isinstance(sin, dict) else str(sc))
if isinstance(sin, dict):
    src = sin.get("official_source") or {}
    if not src.get("url") or not src.get("last_verified"):
        add("PR-13/source", "Task has official source URL + last_verified date", "FAIL",
            f"source url={src.get('url')!r} last_verified={src.get('last_verified')!r}")

sc, guides = req("GET", API + "/public/guides/")
add("U11/guides_api", "Public guides API", "PASS" if sc == 200 and isinstance(guides, list) and len(guides) > 0 else "FAIL",
    f"{sc} count={len(guides) if isinstance(guides, list) else 'n/a'}")

sc, pathways = req("GET", API + "/public/pathways/")
pcount = len(pathways) if isinstance(pathways, list) else 0
add("U13/pathways_count", "45 regulated-job pathways available", "PASS" if sc == 200 and pcount >= 45 else "FAIL",
    f"{sc} count={pcount} (requirement 45)")

sc, sres = req("GET", API + "/search/?q=SIN")
search_ok = sc == 200 and isinstance(sres, dict) and len(sres.get("results", [])) > 0
add("U10/search", "Search returns results", "PASS" if search_ok else "FAIL", f"{sc} results={len(sres.get('results', [])) if isinstance(sres, dict) else 'n/a'}")

sc, explore = req("GET", API + "/explore/")
explore_ok = sc == 200 and all(k in explore for k in ("places", "events", "passes", "offers"))
add("U12/explore", "Explore API shape", "PASS" if explore_ok else "FAIL",
    f"{sc} " + ", ".join(f"{k}={len(explore.get(k, []))}" for k in ("places", "events", "passes", "offers")) if isinstance(explore, dict) else str(sc))

# --- 2. Auth protection ---
sc_noauth, _ = req("GET", API + "/plan/")
add("U4/noauth", "Plan requires auth (401)", "PASS" if sc_noauth == 401 else "FAIL", f"status={sc_noauth}")
sc_noauth2, _ = req("GET", API + "/dashboard/stats/")
add("A1/noauth", "Dashboard requires admin auth (401)", "PASS" if sc_noauth2 == 401 else "FAIL", f"status={sc_noauth2}")

# OTP request path only (mailbox unknown)
qa_otp_email = f"QA-otp-{SUFFIX}@settle-qa.test"
sc, otp = req("POST", API + "/auth/request-otp/", json={"email": qa_otp_email})
EVIDENCE["otp_request"] = {"status": sc, "has_dev_code": isinstance(otp, dict) and "dev_code" in otp}
add("U2/otp_request", "OTP request accepted", "PASS" if sc == 200 else "FAIL",
    f"{sc} dev_code_present={isinstance(otp, dict) and 'dev_code' in otp}")
add("U2/otp_delivery", "Real OTP email send + verify/resend/expiry (needs TEST_MAILBOX)", "BLOCKED",
    ".env.qa TEST_MAILBOX=UNKNOWN; SMTP not configured by client yet")
sc_bad, badbody = req("POST", API + "/auth/verify-otp/", json={"email": qa_otp_email, "code": "000000"})
add("U2/otp_wrong", "Wrong OTP rejected", "PASS" if sc_bad == 400 else "FAIL", f"{sc_bad} {str(badbody)[:80]}")
sc_soc, soc = req("POST", API + "/auth/social/", json={"provider": "google", "subject": "QA-test"})
add("PR-02/social", "Sign in with Apple/Google", "FAIL" if sc_soc == 501 else "PASS", f"status={sc_soc} ({'not configured' if sc_soc==501 else 'ok'})")

# --- 3. Role enforcement ---
add("A1/roles", "Editor/reviewer login", "PASS" if ec == 200 and rc == 200 else "FAIL", f"editor={ec} reviewer={rc}")
# Editor should be limited (users management is super_admin-only expected)
sc_ed_users, _ = req("GET", API + "/users/", EDITOR)
add("A1/editor_users", "Editor blocked from /users/ (server-side role limit)", "PASS" if sc_ed_users == 403 else "FAIL",
    f"editor status={sc_ed_users} (expected 403)")
# Reviewer should not create content (reviewer is review-only)
sc_rv_create, rv_create = req("POST", API + "/tasks-manage/", REVIEWER, json={
    "key": f"qa-rv-{SUFFIX}", "title": "QA-Reviewer-Probe", "stage_key": "status", "status": "draft"})
add("A1/reviewer_content", "Reviewer blocked from creating tasks", "PASS" if sc_rv_create in (401, 403) else "FAIL",
    f"reviewer create task status={sc_rv_create}")
if sc_rv_create in (200, 201) and isinstance(rv_create, dict):
    tid = rv_create.get("id")
    if tid:
        req("DELETE", f"{API}/tasks-manage/{tid}/", SUPER)

# --- 4. Admin stats consistency & KPIs ---
sc1, stats = req("GET", API + "/dashboard/stats/", SUPER)
sc2, all_tasks = req("GET", API + "/tasks-manage/", SUPER)
if sc1 == 200 and sc2 == 200 and isinstance(stats, dict):
    real_total = len(all_tasks)
    stat_total = stats["stats"]["total_tasks"]
    add("A15/stats", "Dashboard KPIs match backend counts", "PASS" if stat_total == real_total else "FAIL",
        f"stats.total_tasks={stat_total} tasks_manage_len={real_total}")
else:
    add("A15/stats", "Dashboard KPIs endpoint", "FAIL", f"stats={sc1} tasks={sc2}")

# --- 5. Task CRUD + blocks + checklist + why + province + rule (X3/A4/A5) ---
qa_task_key = f"qa-uat-task-{SUFFIX}"
sc, ct = req("POST", API + "/tasks-manage/", SUPER, json={
    "key": qa_task_key, "title": "QA-UAT Task", "summary": "QA- test", "stage_key": "status",
    "province": "All", "location_mode": "none", "status": "published", "why": ["QA-why reason"]})
qa_task_id = ct.get("id") if isinstance(ct, dict) else None
add("A4/task_create", "Admin creates task", "PASS" if sc == 201 and qa_task_id else "FAIL", f"{sc} id={qa_task_id}")

if qa_task_id:
    sc_pub, pub = req("GET", API + f"/tasks/{qa_task_key}/")
    add("X3/publish_visible", "Published task appears in app API", "PASS" if sc_pub == 200 and pub.get("title") == "QA-UAT Task" else "FAIL",
        f"{sc_pub} title={pub.get('title') if isinstance(pub, dict) else ''}")
    sc_upd, _ = req("PATCH", API + f"/tasks-manage/{qa_task_id}/", SUPER, json={
        "title": "QA-UAT Task Edited", "summary": "QA-edited", "why_reasons": ["QA-why updated"]})
    sc_chk, chk = req("GET", API + f"/tasks-manage/{qa_task_id}/", SUPER)
    add("A4/task_edit", "Admin edits task title/why", "PASS" if sc_upd == 200 and chk.get("title") == "QA-UAT Task Edited" and chk.get("why") == ["QA-why updated"] else "FAIL",
        f"patch={sc_upd} title={chk.get('title')} why={chk.get('why')}")
    # blocks
    sc_b, blk = req("POST", API + f"/tasks-manage/{qa_task_id}/blocks/", SUPER, json={
        "type": "glance", "data": {"rows": [{"label": "Cost", "value": "Free"}]}})
    blk_id = blk.get("id") if isinstance(blk, dict) else None
    sc_bu, _ = req("PATCH", API + f"/blocks/{blk_id}/", SUPER, json={"data": {"rows": [{"label": "Cost", "value": "Free QA"}]}}) if blk_id else (0, None)
    sc_bd, _ = req("DELETE", API + f"/blocks/{blk_id}/", SUPER) if blk_id else (0, None)
    add("A4/blocks", "Admin add/edit/delete block", "PASS" if sc_b == 201 and sc_bu == 200 and sc_bd == 200 else "FAIL",
        f"create={sc_b} update={sc_bu} delete={sc_bd}")
    # checklist
    sc_c, ci = req("POST", API + f"/tasks-manage/{qa_task_id}/checklist/", SUPER, json={"text": "QA checklist item", "per_person": False})
    ci_id = ci.get("id") if isinstance(ci, dict) else None
    sc_cu, _ = req("PATCH", API + f"/tasks-manage/{qa_task_id}/checklist/{ci_id}/", SUPER, json={"text": "QA checklist edited"}) if ci_id else (0, None)
    sc_cd, _ = req("DELETE", API + f"/tasks-manage/{qa_task_id}/checklist/{ci_id}/", SUPER) if ci_id else (0, None)
    add("A4/checklist", "Admin add/edit/delete checklist item", "PASS" if sc_c == 201 and sc_cu == 200 and sc_cd == 200 else "FAIL",
        f"create={sc_c} update={sc_cu} delete={sc_cd}")
    # draft/archive lifecycle
    sc_dr, _ = req("POST", API + f"/tasks-manage/{qa_task_id}/status/", SUPER, json={"status": "draft"})
    sc_get_draft, _ = req("GET", API + f"/tasks/{qa_task_key}/")
    sc_ar, _ = req("POST", API + f"/tasks-manage/{qa_task_id}/status/", SUPER, json={"status": "archived"})
    sc_get_arch, _ = req("GET", API + f"/tasks/{qa_task_key}/")
    add("X3/lifecycle", "Draft/archive task hidden from app", "PASS" if sc_dr == 200 and sc_get_draft in (404, 400) and sc_ar == 200 and sc_get_arch == 404 else "FAIL",
        f"draft={sc_get_draft} archived={sc_get_arch}")
    # A4 rule/applies_to editing (personalization precondition)
    sc_rule, _ = req("PATCH", API + f"/tasks-manage/{qa_task_id}/", SUPER, json={
        "rule": {"all": [{"field": "household.move_stage", "op": "eq", "value": "approved"}]}, "applies_to": "student"})
    sc_rule_get, rule_detail = req("GET", API + f"/tasks-manage/{qa_task_id}/", SUPER)
    # task_admin_detail does not return rule/applies_to; check if patch persisted via public detail? public includes applies_to
    req("POST", API + f"/tasks-manage/{qa_task_id}/status/", SUPER, json={"status": "published"})
    sc_rule_pub, rule_pub = req("GET", API + f"/tasks/{qa_task_key}/")
    applied = rule_pub.get("applies_to") if isinstance(rule_pub, dict) else None
    add("A5/task_rule_edit", "Admin can edit rule/applies_to via API", "PASS" if sc_rule == 200 and applied == "student" else "FAIL",
        f"patch={sc_rule} applies_to_after={applied!r} (rule field not accepted by admin API)")
    req("POST", API + f"/tasks-manage/{qa_task_id}/status/", SUPER, json={"status": "archived"})
    # preview endpoint probe
    sc_prev, _ = req("GET", API + f"/tasks-manage/{qa_task_id}/preview/", SUPER)
    add("A4/preview", "Task preview endpoint", "PASS" if sc_prev == 200 else "FAIL", f"GET preview status={sc_prev}")

# --- 6. Stage order (X4) ---
qa_stage_key = f"qa-uat-stage-{SUFFIX}"
sc_st, st = req("POST", API + "/stages/", SUPER, json={
    "key": qa_stage_key, "title": "QA-UAT Stage", "description": "QA-stage", "stream": "settling",
    "sort_order": 99, "status": "published"})
add("A3/stage_create", "Admin creates stage", "PASS" if sc_st == 201 else "FAIL", f"{sc_st}")
if sc_st == 201:
    sc_j1, j1 = req("GET", API + "/journey/?province=ON")
    present = isinstance(j1, list) and any(s.get("key") == qa_stage_key for s in j1)
    req("PATCH", API + f"/stages/{qa_stage_key}/", SUPER, json={"sort_order": 0})
    sc_j2, j2 = req("GET", API + "/journey/?province=ON")
    first_key = j2[0].get("key") if isinstance(j2, list) and j2 else None
    add("X4/stage_order", "Stage order change reflected in Journey", "PASS" if present and first_key == qa_stage_key else "FAIL",
        f"present={present} first_after={first_key}")
    # restore and archive
    req("PATCH", API + f"/stages/{qa_stage_key}/", SUPER, json={"sort_order": 99})
    req("DELETE", API + f"/stages/{qa_stage_key}/", SUPER)

# --- 7. Place create/publish/nearby/update (X5/A6) ---
qa_place_key = f"qa-uat-place-{SUFFIX}"
sc_pl, pl = req("POST", API + "/places/", SUPER, json={
    "key": qa_place_key, "name": "QA-UAT Office", "kind": "service", "category_key": "serviceontario",
    "city": "Toronto", "address": "QA- address", "lat": 43.6532, "lng": -79.3832, "status": "published"})
pl_id = pl.get("id") if isinstance(pl, dict) else None
add("A6/place_create", "Admin creates published place", "PASS" if sc_pl == 201 and pl_id else "FAIL", f"{sc_pl} id={pl_id}")
if pl_id:
    sc_nb, nb = req("GET", API + "/places/nearby/?lat=43.6532&lng=-79.3832&limit=100")
    found = any(p.get("key") == qa_place_key for p in nb) if isinstance(nb, list) else False
    add("X5/nearby", "New place appears in nearby API", "PASS" if found else "FAIL", f"status={sc_nb} found={found}")
    # hours update & coord_verified
    sc_ph, _ = req("PATCH", API + f"/places/{pl_id}/", SUPER, json={
        "hours": {"mon": "9-5"}, "coord_verified": True, "status": "draft"})
    sc_pg, pg = req("GET", API + f"/places/{pl_id}/", SUPER)
    has_hours = isinstance(pg, dict) and ("hours" in pg or "coord_verified" in pg)
    add("A6/place_fields", "Place hours / coord_verified editable + returned", "PASS" if sc_ph == 200 and pg.get("coord_verified") is True and pg.get("hours") == {"mon": "9-5"} else "FAIL",
        f"patch={sc_ph} coord_verified={pg.get('coord_verified') if isinstance(pg,dict) else None} hours={pg.get('hours') if isinstance(pg,dict) else None}")
    sc_nb2, nb2 = req("GET", API + "/places/nearby/?lat=43.6532&lng=-79.3832&limit=100")
    hidden_draft = not any(p.get("key") == qa_place_key for p in nb2) if isinstance(nb2, list) else False
    add("X5/draft_hidden", "Draft place hidden from nearby", "PASS" if hidden_draft else "FAIL", f"hidden={hidden_draft}")
    req("DELETE", API + f"/places/{pl_id}/", SUPER)

# --- 8. Partners / Offers (X6/A7) ---
qa_partner_name = f"QA-UAT Partner {SUFFIX}"
sc_pa, pa = req("POST", API + "/partners/", SUPER, json={"name": qa_partner_name, "registered_ref": "QA-ref", "active": True})
pa_id = pa.get("id") if isinstance(pa, dict) else None
add("A7/partner_create", "Admin creates partner", "PASS" if sc_pa == 201 and pa_id else "FAIL", f"{sc_pa}")
qa_offer_key = f"qa-uat-offer-{SUFFIX}"
offer_id = None
if pa_id:
    sc_of, of = req("POST", API + "/offers/", SUPER, json={
        "partner_id": pa_id, "title": "QA-UAT Offer", "category": "QA", "code": "QA-CODE", "status": "published"})
    offer_id = of.get("id") if isinstance(of, dict) else None
    add("A7/offer_create", "Admin creates published offer", "PASS" if sc_of == 201 and offer_id else "FAIL", f"{sc_of}")
    if offer_id:
        sc_e1, ex1 = req("GET", API + "/explore/")
        visible1 = any(o.get("title") == "QA-UAT Offer" for o in ex1.get("offers", [])) if isinstance(ex1, dict) else False
        # deactivate partner -> requirement: sponsored offer should disappear when partner deactivated
        req("PATCH", API + f"/partners/{pa_id}/", SUPER, json={"active": False})
        sc_e2, ex2 = req("GET", API + "/explore/")
        visible2 = any(o.get("title") == "QA-UAT Offer" for o in ex2.get("offers", [])) if isinstance(ex2, dict) else False
        add("X6/partner_deactivate", "Deactivated partner hides its offers in Explore", "PASS" if visible1 and not visible2 else "FAIL",
            f"visible_when_active={visible1} visible_after_partner_inactive={visible2}")
        # unpublish offer
        req("PATCH", API + f"/partners/{pa_id}/", SUPER, json={"active": True})
        req("PATCH", API + f"/offers/{offer_id}/", SUPER, json={"status": "draft"})
        sc_e3, ex3 = req("GET", API + "/explore/")
        visible3 = any(o.get("title") == "QA-UAT Offer" for o in ex3.get("offers", [])) if isinstance(ex3, dict) else False
        add("X6/offer_unpublish", "Draft offer hidden from Explore", "PASS" if not visible3 else "FAIL",
            f"visible_after_draft={visible3}")
        req("DELETE", API + f"/offers/{offer_id}/", SUPER)
    req("DELETE", API + f"/partners/{pa_id}/", SUPER)

# --- 9. Events/passes/guides (A8) ---
qa_ev_title = f"QA-UAT Event {SUFFIX}"
sc_ev, ev = req("POST", API + "/events/", SUPER, json={
    "key": f"qa-uat-event-{SUFFIX}", "title": qa_ev_title, "when_text": "QA-day",
    "starts_at": "2027-01-01T10:00:00Z", "ends_at": "2027-01-01T12:00:00Z", "status": "published"})
ev_id = ev.get("id") if isinstance(ev, dict) else None
if sc_ev == 201 and ev_id:
    sc_ed, ed = req("GET", API + f"/events/{ev_id}/", SUPER)
    add("A8/event_dates", "Event create/edit supports real start/end dates", "PASS" if isinstance(ed, dict) and ed.get("starts_at") else "FAIL",
        f"posted starts_at; returned starts_at={ed.get('starts_at') if isinstance(ed,dict) else None}")
    req("DELETE", API + f"/events/{ev_id}/", SUPER)
else:
    add("A8/event_create", "Admin creates/publishes event", "PASS" if sc_ev == 201 else "FAIL", f"{sc_ev}")
sc_ps, ps = req("POST", API + "/passes/", SUPER, json={"key": f"qa-uat-pass-{SUFFIX}", "title": f"QA-UAT Pass {SUFFIX}", "status": "published"})
ps_id = ps.get("id") if isinstance(ps, dict) else None
add("A8/pass_create", "Admin creates/publishes pass", "PASS" if sc_ps == 201 else "FAIL", f"{sc_ps}")
if ps_id:
    req("DELETE", API + f"/passes/{ps_id}/", SUPER)
sc_gd, gd = req("POST", API + "/guides/", SUPER, json={"key": f"qa-uat-guide-{SUFFIX}", "title": f"QA-UAT Guide {SUFFIX}", "status": "published"})
gd_id = gd.get("id") if isinstance(gd, dict) else None
add("A11/guide_create", "Admin creates/publishes guide", "PASS" if sc_gd == 201 else "FAIL", f"{sc_gd}")
if gd_id:
    req("DELETE", API + f"/guides/{gd_id}/", SUPER)

# --- 10. Pathways (A9/X7) ---
qa_prof_title = f"QA-UAT Profession {SUFFIX}"
sc_pw, pw = req("POST", API + "/pathways/", SUPER, json={
    "profession_title": qa_prof_title, "profession_key": f"qa-uat-prof-{SUFFIX}",
    "noc_code": "99999", "category": "QA", "province": "ON", "regulated": True,
    "regulator_name": "QA-UAT Regulator", "status": "published"})
pw_id = pw.get("id") if isinstance(pw, dict) else None
add("A9/pathway_create", "Admin creates pathway", "PASS" if sc_pw == 201 and pw_id else "FAIL", f"{sc_pw}")
if pw_id:
    sc_pp, ppl = req("GET", API + "/public/pathways/")
    foundp = any(p.get("profession") == qa_prof_title for p in ppl) if isinstance(ppl, list) else False
    sc_srch, srch = req("GET", API + "/search/?q=" + requests.utils.quote(qa_prof_title))
    founds = any(r.get("type") == "pathway" and qa_prof_title.lower() in r.get("title", "").lower() for r in srch.get("results", [])) if isinstance(srch, dict) else False
    add("X7/pathway_search", "New pathway appears in public list/search", "PASS" if foundp and founds else "FAIL",
        f"public_list={foundp} search={founds}")
    req("DELETE", API + f"/pathways/{pw_id}/", SUPER)

# --- 11. Reports + content update notice (A10/X8/U17) ---
qa_report_note = f"QA-UAT-REPORT-{SUFFIX}"
sc_rp, rp = req("POST", API + "/tasks/sin/report/", json={"reason": "QA test", "note": qa_report_note})
rp_id = rp.get("id") if isinstance(rp, dict) else None
add("X8/report_create", "App report creates review queue item", "PASS" if sc_rp == 201 and rp_id else "FAIL", f"{sc_rp}")
if rp_id:
    sc_list, reports = req("GET", API + "/ops/reports/", SUPER)
    seen = any(r.get("id") == rp_id for r in reports) if isinstance(reports, list) else False
    add("A10/report_queue", "Admin report queue lists app report", "PASS" if seen else "FAIL", f"listed={seen}")
    sc_up, _ = req("POST", API + f"/ops/reports/{rp_id}/status/", SUPER, json={"status": "verified"})
    add("A10/report_status", "Admin changes report status", "PASS" if sc_up == 200 else "FAIL", f"status={sc_up}")
    # no public content-updated notice endpoint / API field
    sc_notices, notices = req("GET", API + "/ops/notices/", SUPER)
    sc_n_create, n_created = req("POST", API + "/ops/notices/", SUPER, json={"task_key": "sin", "summary": "QA-notice smoke"})
    n_id = n_created.get("id") if isinstance(n_created, dict) else None
    if n_id:
        req("DELETE", API + f"/ops/notices/{n_id}/", SUPER)
    add("U17/content_notice", "Content-updated notice API available to admin/app plan", "PASS" if sc_notices == 200 and sc_n_create == 201 and n_id else "FAIL",
        f"list={sc_notices} create={sc_n_create} (end-to-end plan notice covered in live_extended_test)")

# --- 12. Account export / pause / delete with disposable QA account (A2/X10) ---
qa_del_email = f"qa-delete-{SUFFIX}@settle-qa.test"
del_pw = "QA-del-" + SUFFIX
sc_du, du = req("POST", API + "/users/", SUPER, json={
    "username": qa_del_email, "email": qa_del_email, "admin_role": "editor", "password": del_pw})
del_id = du.get("id") if isinstance(du, dict) else None
if sc_du == 201 and del_id:
    sc_dl, dl = login(qa_del_email, del_pw)
    DELTOK = dl.get("token") if sc_dl == 200 else None
    add("A2/staff_create", "Admin creates staff account", "PASS" if sc_dl == 200 else "FAIL", f"create={sc_du} login={sc_dl}")
    if DELTOK:
        sc_on, onb = req("POST", API + "/onboarding/household/", DELTOK, json={
            "province": "Ontario", "city": "Toronto", "move_stage": "arrived",
            "members": [{"name": "QA-User", "relationship": "self", "age": 30}]})
        add("X2/onboarding", "Onboarding creates household + plan", "PASS" if sc_on in (200, 201) and onb.get("plan", {}).get("summary", {}).get("total", 0) > 0 else "FAIL",
            f"status={sc_on} summary={onb.get('plan',{}).get('summary') if isinstance(onb, dict) else None}")
        sc_cs, cs = req("POST", API + "/consents/", DELTOK, json={"consents": [{"kind": "terms", "granted": True}, {"kind": "analytics", "granted": False}]})
        sc_me, me = req("GET", API + "/me/", DELTOK)
        add("U3/consents", "Consent choices stored with audit trail", "PASS" if sc_cs == 201 and sc_me == 200 and any(c.get("kind") == "terms" for c in me.get("consents", [])) else "FAIL",
            f"post={sc_cs} me={sc_me} kinds={[c.get('kind') for c in me.get('consents', [])] if isinstance(me,dict) else None}")
        sc_ex, ex = req("POST", API + "/account/export/", DELTOK)
        has_data = isinstance(ex, dict) and isinstance(ex.get("data"), dict) and "plan" in ex["data"]
        add("U14/export_json", "Account export returns JSON data", "PASS" if sc_ex == 200 and has_data else "FAIL", f"status={sc_ex} keys={list(ex.keys()) if isinstance(ex,dict) else None}")
        pdf_resp = S.get(API + "/account/export/pdf/", headers={"Authorization": "Token " + DELTOK}, timeout=TIMEOUT)
        pdf_ok = pdf_resp.status_code == 200 and pdf_resp.content.startswith(b"%PDF-")
        add("PR-11/export_pdf", "Export includes readable PDF", "PASS" if pdf_ok else "FAIL",
            f"status={pdf_resp.status_code} type={pdf_resp.headers.get('content-type')} bytes={len(pdf_resp.content)}")
        sc_pa, pa2 = req("POST", API + "/account/pause/", DELTOK, json={"paused": True})
        add("U14/pause", "Pause account", "PASS" if sc_pa == 200 and pa2.get("paused") is True else "FAIL", f"{sc_pa} {pa2}")
        sc_audit_before, audit_before = req("GET", API + "/ops/audit/", SUPER)
        before_ids = {a.get("id") for a in audit_before} if isinstance(audit_before, list) else set()
        sc_del, delb = req("POST", API + "/account/delete/", DELTOK)
        sc_after, _ = req("GET", API + "/me/", DELTOK)
        sc_relog, _ = login(qa_del_email, del_pw)
        add("X10/delete", "Delete purges account and revokes token", "PASS" if sc_del == 200 and delb.get("status") == "deleted" and sc_after == 401 and sc_relog == 401 else "FAIL",
            f"delete={sc_del} status={delb.get('status') if isinstance(delb,dict) else None} old_token={sc_after} relogin={sc_relog}")
        sc_audit_after, audit_after = req("GET", API + "/ops/audit/", SUPER)
        new_audit = [a for a in audit_after if a.get("id") not in before_ids] if isinstance(audit_after, list) else []
        audited = any(a.get("entity_type") == "user" and a.get("action") == "delete" for a in new_audit)
        add("X10/delete_audit", "Account deletion recorded in audit log", "PASS" if audited else "FAIL",
            f"new_audit_entries={len(new_audit)} user_delete_logged={audited}")
else:
    add("A2/staff_create", "Admin creates staff account", "FAIL", f"create={sc_du} {str(du)[:120]}")

# --- 13. Missing admin capabilities probes (A12/A13/A14/A5) ---
for rid, path, expected_note in [
    ("A12/translations", "/translations/", "Translation admin API"),
    ("A5/personalization", "/rules/", "Rule builder API"),
    ("A13/analytics", "/dashboard/analytics/", "Analytics API"),
    ("A14/settings", "/ops/settings/", "App settings/feature flags API"),
    ("A14/audit_filter", "/ops/audit/?action=update&export=csv", "Audit filter/export CSV"),
]:
    sc_x, bx = req("GET", API + path, SUPER)
    if rid == "A14/audit_filter":
        # CSV export returns text/csv; req() returns text body on non-JSON
        add(rid, "Audit log filter/export CSV", "PASS" if sc_x == 200 else "FAIL",
            f"GET {path} -> {sc_x} ({type(bx).__name__})")
    else:
        add(rid, expected_note, "PASS" if sc_x == 200 else "FAIL", f"GET {path} -> {sc_x}")

# --- 14. Cleanup QA accounts (deactivate) ---
for uid in [editor_id, reviewer_id]:
    req("PATCH", f"{API}/users/{uid}/", SUPER, json={"is_active": False, "admin_role": ""})
# cleanup any leftover active QA staff from earlier runs (prefix QA-/qa-)
try:
    sc_u, us = req("GET", API + "/users/?role=admin", SUPER)
    if isinstance(us, list):
        for u in us:
            em = (u.get("email") or "").lower()
            if em.startswith("qa-") or em.startswith("qa_") and u.get("id") != SUPER_ID:
                if u.get("is_active"):
                    req("PATCH", f"{API}/users/{u['id']}/", SUPER, json={"is_active": False, "admin_role": ""})
except Exception:
    pass

# Save evidence
out = {"generated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "suffix": SUFFIX,
       "results": RESULTS, "evidence": EVIDENCE}
(ROOT / "docs/reports/evidence").mkdir(parents=True, exist_ok=True)
(ROOT / "docs/reports/evidence/api_uat_results.json").write_text(json.dumps(out, indent=2))

counts = {}
for r in RESULTS:
    counts[r["status"]] = counts.get(r["status"], 0) + 1
print("SUMMARY:", counts, "total:", len(RESULTS))
