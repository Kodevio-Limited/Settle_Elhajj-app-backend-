# Settle UAT Report

Date: 2026-12-31 · Branch: `fix/uat-critical` (based on `main` commit `2834292`)

## 1. Executive summary

**VERDICT: NO-GO** for production release.

Why: required inputs were missing (`.env.qa`, Quotation/SoW, TEST_MAILBOX, SMTP, Android emulator) so P0 flows could not be fully proven; live backend/dashboard testing exposed Critical/High defects (role enforcement, hard-coded default credentials, partner/offer rule, missing PDF/translations/push/personalization/metadata); and mobile live E2E was not executable in this environment. Do not claim release readiness until blockers in `docs/BLOCKERS.md` are resolved and the branch is deployed/re-tested.

### Requirement counts (60 rows: PR-01..14, U1..17, A1..15, X1..14)
- **Pass:** 6
- **Fail:** 33
- **Not built:** 3
- **Unknown (blocked/not tested):** 18
- **Total:** 60

## 2. Environment and method

| Item | Value / status |
|---|---|
| Backend | `https://settlebackend.kodevio.com` (live, Django/DRF on Dokploy) |
| Dashboard | `https://settle.kodevio.com` (live, Next.js on Dokploy) |
| `.env.qa` | Missing in repo; created locally with supplied URLs/admin creds + temporary QA staff (gitignored, secrets not printed). `TEST_MAILBOX=UNKNOWN`. |
| Quotation / SoW | **Missing** in repo — see UNKNOWN section in `docs/requirements/REQUIREMENTS.md`. |
| QA staff | Created `qa-editor@settle-qa.test`, `qa-reviewer@settle-qa.test`; both deactivated/roles cleared after tests. |
| API tests | `tests/api/qa_api_test.py` → `docs/reports/evidence/api_uat_console.log`, `api_uat_results.json` (56 checks) |
| Admin UI tests | `tests/e2e/admin/admin_qa.mjs` Playwright/chromium → `docs/reports/evidence/admin_ui_console.log`, `admin_ui_results.json`, screenshots in `evidence/screenshots/` (19 checks) |
| Mobile | `flutter analyze` clean + `flutter test` all 120 tests pass → `evidence/mobile_flutter_tests.log`; live emulator/device E2E **not run** (no AVD/system image, no TEST_MAILBOX). |
| Backend local tests | 25 tests OK (21 original + new regression tests in `apps/api/tests.py`, `apps/api/tests_uat.py`) |
| Cleanup | QA content tasks/stages/places/partners/offers/pathways/events/passes/guides are archived (API soft-delete only); QA staff deactivated; QA report rows (2) cannot be deleted via API (no delete endpoint) — see blockers. |

## 3. What was fixed in code (branch `fix/uat-critical`, NOT yet deployed to live)

These defects were found on the live system, reproduced with tests, then fixed locally; live re-test is pending deployment of this branch:
1. Server-side role enforcement (`IsDashboardAdmin`): editor cannot manage `/users/`; reviewer is read-only except report status; super_admin unrestricted.
2. Removed hard-coded default password from admin login page; `users_api` now requires password ≥8 chars, validates role/duplicate email, no default password; `seed_settle` requires `DJANGO_SUPERUSER_PASSWORD` env; Dokploy compose requires env.
3. `offers_api` POST now generates unique `key`, validates partner/title, supports city/ends_at; fixes 500 on second offer creation.
4. Public Explore/search offers filter `partner__active=True` (deactivated partner hides offers).
5. Place create/update/read supports `hours` + `coord_verified`.
6. Event create/update/read supports `starts_at` + `ends_at` real datetimes.
7. Task create/edit/read supports `rule` + `applies_to`; task official source editing; task preview endpoint `/tasks-manage/<id>/preview/`.
8. Account deletion writes `AuditLog` (system delete with user hash only).
9. Admin login supports case-insensitive email/username fallback; dashboard Sidebar hides Users for non-super_admin; Users form requires password.
10. Added `ensure_admin` management command (earlier, untracked in working tree) committed with QA docs.

Evidence of code fixes: `git show --stat` on branch + local backend tests `Ran 25 tests ... OK`, dashboard `npm run build` success.

## 4. Traceability matrix

| ID | Requirement | Mobile | Admin | Backend | Evidence | Status |
|---|---|---|---|---|---|---|
| PR-01 | Product | Independent guide / not Govt of Canada on first screen | Not tested | n/a | n/a | mobile live blocked (no emulator); static Flutter tests pass | Unknown |
| PR-02 | Product | Apple/Google/email OTP + guest | Not tested | n/a | Fail | live /auth/social 501; request-otp 200, wrong code 400; delivery BLOCKED (no mailbox/SMTP) | Fail |
| PR-03 | Product | No uploads/ID numbers/birthdates | Not tested | Not tested | Not tested | no live PII-negative test; model has age_range/flags only (code) | Unknown |
| PR-04 | Product | Status optional, never eligibility | Not tested | n/a | Not tested | onboarding without status works live X2; eligibility rule not isolated | Unknown |
| PR-05 | Product | Deterministic rules plan + why on every task | Not tested | Not built | Pass | X2 live plan total=64; /tasks/sin why present; A5 rule editing missing | Unknown |
| PR-06 | Product | Official→Free→Sponsored order, labels, partner no data, hide sponsored | Not tested | Fail | Fail | X6 live: deactivated partner offers remain in /explore; fix pending; order not UI-tested | Fail |
| PR-07 | Product | No advice, crisis offline, Leave quickly | Pass (local widget test) | n/a | n/a | mobile_flutter_tests.log section7 / S21 pass; live device not tested | Pass |
| PR-08 | Product | Offline plan/checklists/crisis cached | Not tested | n/a | n/a | no live offline/slow-network device test | Unknown |
| PR-09 | Product | EN/FR/AR + RTL + translations | Pass (RTL local test) | Fail | Fail | S21 RTL widget test pass; /translations 404 live; admin translation not built | Fail |
| PR-10 | Product | Approx location or 3-char postal, not stored | Not tested | n/a | Pass | live nearby lat/lng works & places never store location (API evidence) | Unknown |
| PR-11 | Product | Delete purge/revoke, export JSON+PDF, pause keeps data | Not tested | Not tested | Fail | export JSON/pause/delete/revoke live pass; PDF missing; delete audit missing live | Fail |
| PR-12 | Product | 45 pathways from regulator, [confirm] hidden, BC/QC/MB variants | Not tested | Fail | Fail | live public pathways count=44; static app 33; [confirm] not verified | Fail |
| PR-13 | Product | Official source + last_verified; reports queue | Not tested | Pass | Fail | live /tasks/sin official_source url='' last_verified=None; report queue+status live pass | Fail |
| PR-14 | Product | No mock fallbacks in production build | Not tested | Fail | n/a | login page exposes default password live FAIL; admin KPI real PASS; Flutter has 33 demo markers | Fail |
| U1 | App | Welcome language/actions/guest | Not tested | n/a | n/a | local widget/nav tests S01 pass; live device not run | Unknown |
| U2 | App | Email OTP real send/verify/resend/expiry/errors; Apple/Google | Not tested | n/a | Fail | live social=501; OTP delivery blocked; wrong code=400 | Fail |
| U3 | App | Consent choices stored with audit; notif/location prompts; postal fallback | Not tested | n/a | Pass | live POST /consents 201, GET /me shows terms+analytics | Unknown |
| U4 | App | Onboarding 5 steps/household/priorities/backend plan | Not tested | n/a | Pass | live onboarding X2: household+plan total 64 | Unknown |
| U5 | App | Home/Journey stages/progress/locked/member filter/move-stage | Not tested | n/a | Pass | live journey 13 stages, task states API; mobile live not run | Unknown |
| U6 | App | 7-block task template, done/unlock/snooze/dismiss/report/checklist/province | Not tested | n/a | Pass | live task detail blocks=5 checklist=3; report/state APIs tested; preview fail is admin | Unknown |
| U7 | App | Nearby API places, directions, hours, report problem | Not tested | n/a | Pass | live place create->nearby found; draft hidden | Unknown |
| U8 | App | Push/local reminders, calendar, quiet hours | Not tested | n/a | Fail | backend stores reminders; no push delivery worker (X14) | Fail |
| U9 | App | Family add/edit/remove, recalc diff, life events, invite link | Not tested | n/a | Fail | onboarding/household live pass; invite link not built; removal mobile not live-tested | Fail |
| U10 | App | Search tasks/places/guides/empty | Not tested | n/a | Pass | live /search?q=SIN results=6 | Unknown |
| U11 | App | Help directory, groups, check-in, just today, crisis, leave quickly | Pass (local widget test) | n/a | Pass | public guides API 8 live; local section7 tests pass; guide content not rendered dynamically | Unknown |
| U12 | App | Explore passes/places/events/offers/saved/filters/city/sponsored | Not tested | Fail | Pass | explore API shape live pass; saved local-only in app; partner filter live fail | Fail |
| U13 | App | Occupation search, all-jobs index, pathways | Not tested | Fail | Fail | create pathway->search live pass; count 44 vs 45; mobile live not tested | Fail |
| U14 | App | Profile/language/privacy/export/signout/pause/delete/web delete | Not tested | n/a | Fail | export JSON/pause/delete live pass; PDF+audit fail; mobile live not tested | Fail |
| U15 | App | Guest/offline/location denied/server error/error states | Pass (local widget test) | n/a | n/a | local section tests pass; live device not tested | Unknown |
| U16 | App | Partner detail/how we choose/legal help | Not tested | n/a | n/a | static screens; no live mobile test | Unknown |
| U17 | App | Content-updated notice after source change | Not tested | Fail | Fail | no public notice field/endpoint; source monitor not built | Fail |
| A1 | Admin | Login/logout/roles server-enforced/no default passwords/staff invite | n/a | Fail | Fail | logged-out 401 PASS; editor /users=200 FAIL; reviewer create task=201 FAIL; login hint FAIL; invite not built | Fail |
| A2 | Admin | Users list/open household+progress/pause/delete/export; staff create/role/deactivate | n/a | Fail | Pass | staff create live 201/login 200; no admin household/progress view; delete/export via account API pass | Fail |
| A3 | Admin | Stages CRUD/order/publish/archive/translations | n/a | Fail | Fail | stage create/order X4 live pass; translations missing | Fail |
| A4 | Admin | Tasks CRUD/blocks/checklist/why/province/source+verified/preview/translations | n/a | Fail | Fail | blocks/checklist/lifecycle live pass; preview 404; rule/source fields ignored live (fix pending); translations missing | Fail |
| A5 | Admin | Personalization rules builder + sample profile tester | n/a | Not built | Not built | GET /rules 404; task PATCH rule/applies_to ignored live (fixed in code) | Not built |
| A6 | Admin | Locations CRUD coords/category/hours/verification/linked tasks | n/a | Fail | Fail | create/publish/nearby/draft live pass; hours/coord_verified not editable/returned live (fix pending) | Fail |
| A7 | Admin | Partners create/edit/activate/delete; offers create/edit; labels/order | n/a | Fail | Fail | partner create pass; offer POST 500 on second create live (key bug fixed pending); inactive partner offers visible live | Fail |
| A8 | Admin | Explore places/events with dates/passes/offers | n/a | Fail | Fail | event/pass/guide create pass; event starts_at/ends_at dropped live (fix pending); admin UI date fields missing | Fail |
| A9 | Admin | Pathways create/edit/delete 45 professions/source/hide confirm | n/a | Fail | Fail | create->public list+search live pass; only 44 seeded; source/confirm handling incomplete | Fail |
| A10 | Admin | Reports queue assign/verify/dismiss/link/source-monitor updates | n/a | Fail | Fail | queue list+status live pass; assign/link/source monitor not built | Fail |
| A11 | Admin | FAQ and content pages | n/a | Fail | Not built | guide create/list live pass; block/pages/FAQ management not built | Fail |
| A12 | Admin | EN/FR/AR text management | n/a | Not built | Not built | GET /translations 404; no admin UI | Not built |
| A13 | Admin | Real analytics users/completion/drop-off/partner clicks | n/a | Fail | Fail | dashboard KPIs real pass; /dashboard/analytics 404; no drop-off/partner clicks | Fail |
| A14 | Admin | Audit filter/export; settings/notification templates/feature flags | n/a | Fail | Fail | audit page loads; filters/export ignored/404; settings 404 | Fail |
| A15 | Admin | Dashboard KPIs from real data only | n/a | Pass | Pass | Playwright KPI cards match /dashboard/stats (users=6, published=88); no fake KPI fallback | Pass |
| X1 | Cross | Sign up in app -> appears in admin | Not tested | Not tested | Blocked | no TEST_MAILBOX/SMTP; OTP verify cannot complete | Unknown |
| X2 | Cross | Onboarding -> plan app + visible admin | Not tested | Fail | Pass | live onboarding creates household plan=64; admin lacks household/progress view; mobile live not tested | Fail |
| X3 | Cross | Admin edit/publish/draft/archive task -> app changes | Not tested | Pass | Pass | live task create/edit/publish/draft/archive reflected in public /tasks; Flutter remote task test pass | Pass |
| X4 | Cross | Admin stage order -> Journey changes | n/a | Pass | Pass | live stage sort_order changed; journey first key changed | Pass |
| X5 | Cross | Admin adds place -> Nearby/task map shows | Not tested | Pass | Pass | live place create -> /places/nearby found; draft hidden | Pass |
| X6 | Cross | Partner/offer activate/deactivate -> Explore; sponsored last | Not tested | Fail | Fail | live partner deactivated but offer remained visible; fixed pending deploy | Fail |
| X7 | Cross | Admin adds pathway -> occupation search finds it | Not tested | Pass | Pass | live create pathway -> public list+search true | Pass |
| X8 | Cross | Report outdated -> queue -> verify -> content-updated notice | Not tested | Fail | Fail | report create/queue/status live pass; content-updated notice not built | Fail |
| X9 | Cross | Done/snooze/dismiss survive restart and sync | Not tested | Not tested | Not tested | local integration tests pass; live mobile restart not run; backend state APIs tested in earlier run | Unknown |
| X10 | Cross | Pause/delete/export -> admin/audit/data removed | Not tested | Fail | Fail | live export/pause/delete/revoke pass; PATCH removes data; delete audit new_entries=0 FAIL live (fix pending) | Fail |
| X11 | Cross | Language switch + RTL + admin translations appear | Pass (local RTL) | Not built | Not built | S21 RTL local pass; translations API/UI missing | Fail |
| X12 | Cross | Permissions: logged-out blocked; editor/reviewer/super limits | n/a | Fail | Fail | logged-out 401 pass; editor users 200, reviewer create task 201 live FAIL (fix pending) | Fail |
| X13 | Cross | Admin changes personalization rule -> test plan changes | n/a | Not built | Not built | rule builder missing; task rule edit fixed pending | Not built |
| X14 | Cross | Reminder actually delivered | Not tested | n/a | Fail | no APNs/FCM/email worker; reminder stored only | Fail |

## 5. Cross-system results X1–X14

| ID | Result | Evidence |
|---|---|---|
| X1 | Unknown / Blocked | Login request accepted; no OTP mailbox/SMTP to complete sign-up → user-appears-in-admin flow unproven. |
| X2 | Fail (mobile live not tested; admin view missing) | Live onboarding creates household + plan total=64 (API evidence); admin has no user household/progress detail view. |
| X3 | Pass (API) | Task CRUD/publish/draft/archive reflected on public `/tasks/`; Flutter fake-API integration test verified remote task rendering. |
| X4 | Pass | QA stage created, sort_order→0, `/journey/` first key changed, restored/archived. |
| X5 | Pass (API) | QA place created published→`/places/nearby/` found it; draft hidden; hours/verified API fix pending. |
| X6 | Fail | Partner active→offer visible; partner deactivated→offer still visible (live). Fixed in code pending deploy. |
| X7 | Pass | QA pathway create→public pathways list + `/search/` found it. |
| X8 | Fail | Report POST→admin queue→status OK; no content-updated notice/source monitor. |
| X9 | Unknown | Backend task-state endpoints tested earlier locally; live mobile restart/persistence not run. |
| X10 | Fail | Export/pause/delete/revoke pass live; account-delete audit missing on live (`new_audit_entries=0`); PDF missing. Fixed in code pending deploy. |
| X11 | Fail | RTL local widget test passes; translations admin/API 404. |
| X12 | Fail (live) | Logged-out 401 pass; editor GET /users=200 and reviewer POST task=201 live failures. Fixed in code pending deploy. |
| X13 | Not built | Rule builder UI/API absent; task rule edit fixed pending. |
| X14 | Fail | Reminder stored in DB; no APNs/FCM/email delivery worker. |

## 6. Defect list

| ID | Severity | Area | Steps / Expected / Actual | Status |
|---|---|---|---|---|
| D-01 | Critical | Backend authz | Editor opens `/users/` (200) and reviewer creates task (201); expected 403. Reproduced live. | Fixed in code `fix/uat-critical`, pending deploy/re-test |
| D-02 | Critical | Security/UX | Login page publicly shows default admin creds; seed/users API had hard-coded default passwords. Expected no defaults. Reproduced live + code. | Fixed in code, pending deploy |
| D-03 | Critical | Auth | POST `/auth/social/` returns 501; expected Apple/Google sign-in. | Open — provider credentials not configured |
| D-04 | Critical | Auth | Live OTP email send/verify/resend/expiry not testable; no SMTP/TEST_MAILBOX configured. | Open — external blocker |
| D-05 | High | Partners/Explore | Deactivate partner; its published offer remains in `/explore/`. Expected hidden. Reproduced live. | Fixed in code, pending deploy |
| D-06 | High | Admin offers | POST `/offers/` second offer returns 500 (missing unique key). | Fixed in code, pending deploy |
| D-07 | High | Content | Public pathways=44 vs requirement 45; client list missing. | Open — confirm scope/content |
| D-08 | High | Content | `/tasks/sin/` official_source url='' and last_verified=None. | Open — content data |
| D-09 | High | Account | Export has JSON only; PDF missing. | Open — not built |
| D-10 | High | Content updates | No public content-updated notice/endpoint; source monitor missing. | Open — not built |
| D-11 | High | Admin/i18n | `/translations/` 404; no EN/FR/AR admin. | Open — not built |
| D-12 | High | Admin rules | `/rules/` 404; task PATCH rule/applies_to ignored live. | API fixed pending deploy; builder UI still open |
| D-13 | High | Admin events | POST event with starts_at/ends_at; response list drops dates. | Fixed API pending deploy; admin UI date fields open |
| D-14 | High | Admin places | PATCH hours/coord_verified ignored and GET omits hours. | Fixed API pending deploy; admin UI fields open |
| D-15 | High | Admin tasks | GET preview 404. | Fixed API pending deploy; preview UI open |
| D-16 | High | Audit | App account delete produces 0 new audit entries. | Fixed code, pending deploy/re-test |
| D-17 | High | Mobile/product | Flutter production still contains 33 demo/fallback data markers (PR-14); static Help/Explore/Province/Occupation content. | Open — requires mobile refactor |
| D-18 | High | Mobile E2E | No device/AVD/system image; no live mobile UAT/screenshots/back/offline/text-scale/RTL tests. | Blocked — environment |
| D-19 | Medium | Admin users | Staff invite flow not built; admin cannot view a user's household/progress; account export/delete not in admin UI. | Partially fixed; remainder open |
| D-20 | Medium | Admin audit/settings | Audit filter/export ignored/404; settings/feature flags/notification templates 404. | Open — not built |
| D-21 | Medium | Analytics | KPIs real, but no onboarding completion/drop-off/partner-click analytics. | Open — partial |
| D-22 | Medium | FAQ/Guides | Guide basic create works; block editing/FAQ/pages not built; mobile Help ignores backend guides. | Open — partial |
| D-23 | Medium | QA cleanup | QA reports (2) cannot be deleted via API; QA content/stages remain archived due soft delete. | Open — cleanup limitation |
| D-24 | Low | Admin UI console | Two 404 resource console errors during Playwright pass (not captured URL). | Open — investigate |
| D-25 | Medium | Mobile saved/checklists | Explore saved items are local-only; standalone Checklist screen local-only; reminder/saved API not wired end-to-end. | Open |

## 7. Known admin-gap closure table

| Gap | Status | Evidence |
|---|---|---|
| Login and roles | Fail on live (fix pending) | logged-out 401 pass; editor/reviewer over-permission live; login hint live; fix in branch |
| App-to-backend connection | Partial | health/journey/explore/search/onboarding/tasks/account endpoints live pass; mobile live not tested |
| Personalization builder | Not built | `/rules/` 404, `/dashboard/analytics/` 404 |
| EN/FR/AR content | Not built | `/translations/` 404 |
| Events and passes | Partial/Fix pending | create pass; event dates dropped live (fixed pending) |
| Offers and partner CRUD | Partial/Fix pending | partner create pass; offer POST 500 live (fixed pending); partner deactivation fail live (fixed pending) |
| Location coordinates/verification/delete | Partial/Fix pending | create/nearby/draft pass; hours/verified fail live (fixed pending); delete soft-archives |
| User household/progress view | Not built | no admin endpoint/UI for household/progress detail |
| Real analytics | Partial | KPIs real pass; drop-off/partner clicks missing |
| FAQ and pages | Partial | guide basic create/list only |
| Settings | Not built | `/ops/settings/` 404 |
| Block edit/reorder/delete | Pass | live block create=201 update=200 delete=200 |
| Working search/notifications/errors | Partial | admin header search works; backend search works; notifications delivery missing; error states local tests only |

## 8. Blockers (see `docs/BLOCKERS.md`)

1. Provide/fill `.env.qa` (URLs, QA role accounts, `TEST_MAILBOX`) and configure SMTP in Dokploy.
2. Provide Quotation/SoW or confirm scope (45 occupations, Phase 1 integrations, SLAs, legal wording).
3. Provide Android emulator/device (with system image) and APK build against live API for mobile UAT.
4. Configure Apple/Google social sign-in credentials and backend verification.
5. Decide owners/timeline for missing product features (PDF export, push delivery, translations, personalization builder, analytics/settings, source monitor/content-updated notice, mock fallback removal, 45th pathway, source metadata).
6. Deploy `fix/uat-critical` branch and re-run `tests/api/qa_api_test.py` + admin Playwright + mobile E2E after environment is available.

## 9. Artifacts

- `docs/requirements/REQUIREMENTS.md`
- `docs/reports/evidence/api_uat_console.log`, `api_uat_results.json`
- `docs/reports/evidence/admin_ui_console.log`, `admin_ui_results.json`, `screenshots/`
- `docs/reports/evidence/mobile_flutter_tests.log`
- `tests/api/qa_api_test.py`
- `tests/e2e/admin/admin_qa.mjs`
- `tests/e2e/mobile/README.md`, `run_mobile_e2e.sh`
- `tests/e2e/cross_system/run_cross_system.sh`
- `docs/BLOCKERS.md`
