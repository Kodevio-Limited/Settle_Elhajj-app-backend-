#!/usr/bin/env python3
"""Live end-to-end checks for Phase 3 features (PDF, translations, notices, rules, analytics, details)."""
import json, time, sys, os
from pathlib import Path
import requests

ROOT = Path(__file__).resolve().parents[2]
ENV = {}
for line in (ROOT / ".env.qa").read_text().splitlines():
    if "=" in line and not line.strip().startswith("#"):
        k, v = line.split("=", 1); ENV[k.strip()] = v.strip()
API = ENV["BACKEND_URL"].rstrip("/")
S = requests.Session()
SUFFIX = str(int(time.time()))
RESULTS = []
def add(req, name, ok, detail):
    st = "PASS" if ok else "FAIL"
    RESULTS.append({"id": req, "test": name, "status": st, "detail": detail})
    print(f"[{st}] {req} {name}: {detail}")
def req(method, path, token=None, **kw):
    h = dict(kw.pop("headers", {}))
    if token: h["Authorization"] = f"Token {token}"
    if "json" in kw: h["Content-Type"] = "application/json"
    r = S.request(method, API + path, headers=h, timeout=25, **kw)
    try: body = r.json()
    except Exception: body = r.content[:100]
    return r.status_code, body

sc, login = req("POST", "/auth/admin-login/", json={"email": ENV["QA_SUPER_EMAIL"], "password": ENV["QA_SUPER_PASSWORD"]})
if sc != 200:
    print("FATAL admin login", sc); sys.exit(2)
SUPER = login["token"]
H = {"Authorization": f"Token {SUPER}", "Content-Type": "application/json"}

# 1. QA task
qa_key = f"qa-live-ext-{SUFFIX}"
sc, t = req("POST", "/tasks-manage/", SUPER, json={"key": qa_key, "title": "QA-Live-Extended Task", "summary": "QA",
    "stage_key": "status", "province": "All", "status": "published", "why": ["QA why"]})
tid = t.get("id") if isinstance(t, dict) else None
add("EXT/task_create", "Create QA task", sc == 201 and bool(tid), f"{sc}")

if tid:
    # 2. Translation CRUD + public overlay
    sc, tr = req("POST", "/translations/", SUPER, json={"entity_type": "task", "entity_id": tid,
        "field": "title", "lang": "fr", "value": "QA-Titre Francais"})
    tr_id = tr.get("id") if isinstance(tr, dict) else None
    sc2, fr = req("GET", f"/tasks/{qa_key}/?province=ON&lang=fr")
    sc3, en = req("GET", f"/tasks/{qa_key}/?province=ON&lang=en")
    sc4, bundle = req("GET", "/public/translations/?lang=fr")
    overlay_ok = sc2 == 200 and fr.get("title") == "QA-Titre Francais" and en.get("title") == "QA-Live-Extended Task"
    bundle_ok = sc4 == 200 and any(x.get("value") == "QA-Titre Francais" for x in bundle.get("translations", []))
    add("EXT/translation_overlay", "Translation admin CRUD + public ?lang=fr overlay + English fallback", sc == 201 and overlay_ok and bundle_ok,
        f"create={sc} fr_title={fr.get('title') if isinstance(fr,dict) else None} fallback={en.get('title') if isinstance(en,dict) else None} bundle={bundle_ok}")
    if tr_id:
        scd, _ = req("DELETE", f"/translations/{tr_id}/", SUPER)
        add("EXT/translation_delete", "Delete translation", scd == 200, scd)
    sc_ent, ent = req("GET", "/translations/entities/", SUPER)
    add("EXT/translation_entities", "Translation content entities endpoint", sc_ent == 200 and bool(ent.get("items")), f"{sc_ent} items={len(ent.get('items', [])) if isinstance(ent,dict) else 'n/a'}")

    # 3. Rules: condition changes test profile
    req("PATCH", f"/rules/{tid}/", SUPER, json={"rule": {"all": [{"field": "household.move_stage", "op": "eq", "value": "approved"}]},
        "applies_to": "adult", "why": ["QA conditional why"]})
    sc_a, ra = req("POST", "/rules/test/", SUPER, json={"province": "ON", "move_stage": "approved",
        "members": [{"role": "adult", "flags": {}}]})
    sc_b, rb = req("POST", "/rules/test/", SUPER, json={"province": "ON", "move_stage": "arrived",
        "members": [{"role": "adult", "flags": {}}]})
    in_a = any(x.get("key") == qa_key for x in ra.get("tasks", [])) if isinstance(ra, dict) else False
    in_b = any(x.get("key") == qa_key for x in rb.get("tasks", [])) if isinstance(rb, dict) else False
    add("EXT/rules_test", "Rules builder condition changes generated plan", sc_a == 200 and sc_b == 200 and in_a and not in_b,
        f"approved_match={in_a} arrived_match={in_b}")
    req("PATCH", f"/rules/{tid}/", SUPER, json={"rule": {}, "applies_to": ""})

    # 4. Content-updated notice -> plan -> seen
    sc_n, notice = req("POST", "/ops/notices/", SUPER, json={"task_key": qa_key, "summary": "QA notice: steps changed"})
    nid = notice.get("id") if isinstance(notice, dict) else None
    add("EXT/notice_create", "Create content-updated notice", sc_n == 201 and bool(nid), f"{sc_n}")
    # disposable student user & onboarding
    del_email = f"qa-notice-{SUFFIX}@settle-qa.test"; del_pw = "qaPass" + SUFFIX
    sc_u, u = req("POST", "/users/", SUPER, json={"username": del_email, "email": del_email, "admin_role": "editor", "password": del_pw})
    uid = u.get("id") if isinstance(u, dict) else None
    utok = None
    if sc_u == 201 and uid:
        sc_l, lr = req("POST", "/auth/admin-login/", json={"email": del_email, "password": del_pw})
        utok = lr.get("token") if isinstance(lr, dict) else None
    if utok:
        sc_ob, ob = req("POST", "/onboarding/household/", utok, json={"province": "Ontario", "city": "Toronto",
            "move_stage": "arrived", "members": [{"name": "QA-User", "relationship": "self", "age": 30}]})
        sc_p, plan = req("GET", "/plan/", utok)
        task_entry = None
        if isinstance(plan, dict):
            for st in plan.get("stages", []):
                for x in st.get("tasks", []):
                    if x.get("key") == qa_key: task_entry = x
        notice_ok = bool(task_entry and task_entry.get("notice") and task_entry["notice"].get("id") == nid)
        add("EXT/plan_notice", "Plan includes unseen content-updated notice", sc_p == 200 and notice_ok,
            f"plan={sc_p} notice_present={notice_ok}")
        sc_seen, _ = req("POST", f"/plan/notices/{nid}/seen/", utok)
        sc_p2, plan2 = req("GET", "/plan/", utok)
        te2 = None
        if isinstance(plan2, dict):
            for st in plan2.get("stages", []):
                for x in st.get("tasks", []):
                    if x.get("key") == qa_key: te2 = x
        cleared = sc_seen == 200 and (not te2 or not te2.get("notice"))
        add("EXT/notice_seen", "Mark notice seen clears it from plan", cleared, f"mark={sc_seen} cleared={cleared}")
        # 5. PDF export + JSON export formats
        sc_pdf, pdf = req("GET", "/account/export/pdf/", utok)
        pdf_ok = sc_pdf == 200 and isinstance(pdf, bytes) and pdf.startswith(b"%PDF-")
        add("EXT/pdf_export", "Readable PDF export endpoint", pdf_ok, f"{sc_pdf} bytes={len(pdf) if isinstance(pdf,bytes) else 'n/a'}")
        sc_ex, ex = req("POST", "/account/export/", utok, json={})
        add("EXT/json_export", "JSON export + formats metadata", sc_ex == 200 and isinstance(ex, dict) and "json" in ex.get("formats", []) and "pdf" in ex.get("formats", []), f"{sc_ex} formats={ex.get('formats') if isinstance(ex,dict) else None}")
        # 6. Admin user detail household + plan
        sc_ud, ud = req("GET", f"/users/{uid}/", SUPER)
        ud_ok = sc_ud == 200 and isinstance(ud, dict) and ud.get("household") and isinstance(ud.get("plan_summary"), dict)
        add("EXT/user_detail", "Admin user detail includes household + plan progress", ud_ok,
            f"{sc_ud} members={len((ud.get('household') or {}).get('members', [])) if isinstance(ud,dict) else 0}")
        # account delete cleanup
        sc_del, _ = req("POST", "/account/delete/", utok, json={})
        add("EXT/user_cleanup", "Disposable QA account deleted", sc_del == 200, sc_del)
    else:
        add("EXT/notice_flow", "Create disposable user for plan notice test", False, f"user={sc_u} login_token={bool(utok)}")
    if nid: req("DELETE", f"/ops/notices/{nid}/", SUPER)
    # archive QA task cleanup
    req("DELETE", f"/tasks-manage/{tid}/", SUPER)

# 7. Analytics, settings, user detail, sources metadata
sc_an, an = req("GET", "/dashboard/analytics/", SUPER)
add("EXT/analytics", "Analytics endpoint real aggregate metrics", sc_an == 200 and isinstance(an, dict) and "onboarding_completion_percent" in an.get("users", {}) and "completion_percent" in an.get("tasks", {}), f"{sc_an}")
sc_set, st = req("GET", "/ops/settings/", SUPER)
add("EXT/settings_get", "Settings GET", sc_set == 200 and isinstance(st, dict) and "settings" in st, f"{sc_set}")
sc_pub_set, ps = req("GET", "/public/settings/")
add("EXT/settings_public", "Public settings endpoint", sc_pub_set == 200 and isinstance(ps, dict) and "settings" in ps, f"{sc_pub_set}")
sc_src, srcs = req("GET", "/ops/sources/", SUPER)
all_meta = isinstance(srcs, list) and len(srcs) > 0 and all(s.get("url") and s.get("last_verified") for s in srcs)
add("EXT/source_metadata", "All official sources have URL + last_verified", all_meta,
    f"count={len(srcs) if isinstance(srcs,list) else 'n/a'} missing_url={len([s for s in srcs if isinstance(srcs,list) and not s.get('url')]) if isinstance(srcs,list) else 'n/a'}")

# 8. Offer click aggregate
sc_pa, pa = req("POST", "/partners/", SUPER, json={"name": f"QA-Click-Partner-{SUFFIX}", "registered_ref": "QA", "active": True})
pa_id = pa.get("id") if isinstance(pa, dict) else None
if pa_id:
    sc_of, of = req("POST", "/offers/", SUPER, json={"partner_id": pa_id, "title": f"QA-Click-Offer-{SUFFIX}", "category": "QA", "status": "published"})
    oid = of.get("id") if isinstance(of, dict) else None
    okey = of.get("key") if isinstance(of, dict) else None
    if oid and okey:
        sc_cl, cl = req("POST", f"/public/offers/{okey}/click/", json={})
        add("EXT/offer_click", "Aggregate sponsored offer click counter", sc_cl == 200 and cl.get("clicks") == 1, f"{sc_cl} {cl}")
        req("DELETE", f"/offers/{oid}/", SUPER)
    req("DELETE", f"/partners/{pa_id}/", SUPER)

out = {"generated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "results": RESULTS}
(ROOT / "docs/reports/evidence/live_extended_results.json").write_text(json.dumps(out, indent=2))
counts = {}
for r in RESULTS: counts[r["status"]] = counts.get(r["status"], 0) + 1
print("SUMMARY:", counts, "total:", len(RESULTS))
