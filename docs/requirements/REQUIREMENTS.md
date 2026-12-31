# Settle — QA Requirements Baseline

Generated from available sources only.
**Missing source warning:** No client Quotation / Statement of Work exists in the repository (`find` search). Anything that depends on commercial scope, acceptance criteria, delivery dates, or undocumented features is marked **UNKNOWN** rather than invented. `.env.qa` was also not present at baseline time.

Source keys:
- **SOW-MISSING** — Quotation / Scope of Work not found in repo.
- **BRIEF** — `settle_app/docs/MASTER_BRIEF.md` (R1–R7 + navigation rules).
- **NAV** — `settle_app/docs/spec/navigation_screens.csv` and `navigation_edges.csv`.
- **AUDIT** — `settle_app/docs/CLIENT_REQUIREMENTS_AUDIT.md`.
- **SEED** — QA mission seed requirements (U1–U17, A1–A15, X1–X14, product rules).

Priorities: P0 = release blocker, P1 = required for scope, P2 = enhancement.
`(★)` = standard admin scope not shown in the design; confirm with client.

## Product rules (cross-cutting)

| ID | Requirement | Source | Actor | Priority | App screens | Admin module | API endpoint |
|---|---|---|---|---|---|---|---|
| PR-01 | Independent guide; not affiliated with Government of Canada, stated on first screen | SEED/BRIEF | App user | P0 | 1.1 Welcome | — | — (static) |
| PR-02 | Sign in with Apple, Google, or email OTP; guest "Explore without an account" works | SEED | App user | P0 | 1.1, 1.2, 1.3, 1.4, 9.1 | — | `/auth/social/`, `/auth/request-otp/`, `/auth/verify-otp/` |
| PR-03 | No document uploads, ID numbers, birthdates, medical records; children nickname + age range only | SEED/BRIEF | App/Admin | P0 | 1.5, 2.4–2.9, 4.x, 6.x, 8.3 | Users, Households | — (data model constraint) |
| PR-04 | Status optional and never decides eligibility | SEED/BRIEF | App user | P0 | 2.3 Onboarding status | — | `/onboarding/household/` |
| PR-05 | Deterministic rules-engine plan from stage, province, city, optional status, household, priorities; every task shows "why" | SEED/BRIEF | App user | P0 | 2.7, 2.8, 3.1, 4.x | Tasks / Personalization | `/onboarding/household/`, `/plan/` |
| PR-06 | Lists order: Official → Free help → Sponsored; Sponsored labelled; no user data to partners; hidden by user option | SEED/BRIEF | App user | P0 | 4.x, 13.x, 20.x | Tasks, Partners, Offers | `/explore/`, `/tasks/<key>/` |
| PR-07 | No legal/immigration/financial/medical advice; wellbeing not therapy; crisis lines offline; "Leave quickly" exists | SEED/BRIEF | App user | P0 | 7.5, 21.4, disclaimers | — | — (bundled) |
| PR-08 | Offline: plan, checklists, crisis numbers cached | SEED/BRIEF | App user | P1 | 9.2 Offline | — | — (local cache) |
| PR-09 | Languages EN, FR, AR with RTL | SEED/BRIEF | App user | P1 | 1.1, 8.5, 21.15, 21.16 | Translations (★) | `Translation` model / admin translation APIs |
| PR-10 | Approximate location only or 3-char postal area; not stored | SEED/BRIEF | App user | P1 | 1.7, 9.3, 5.1 | — | `/places/nearby/` (no storage) |
| PR-11 | Account deletion purges profile, plan, reminders, search index, email provider, analytics, Apple token; export JSON + PDF; pause keeps data, stops push/email | SEED/BRIEF | App user | P0 | 8.4, 8.7–8.11 | Users | `/account/delete/`, `/account/export/`, `/account/pause/` |
| PR-12 | 45 regulated-job pathways from regulator sources; [confirm] hidden until verified; province variants BC/QC/MB | SEED/BRIEF | App user/Admin | P1 | 22.x, 12.x | Pathways | `/public/pathways/`, `/public/pathways/<key>/` |
| PR-13 | Content has official source + last-verified date; outdated reports go to review queue | SEED/BRIEF | Admin/App | P1 | 4.x, 5.7 | Reports, Sources | `/tasks/<key>/report/`, `/ops/reports/` |
| PR-14 | Production build contains no mock fallbacks (no fake KPI numbers, fake OTP acceptance, demo persona unless DEMO=true) | SEED | Engineering | P0 | All | Dashboard home/login | — |

## App user actions

| ID | Requirement | Source | Actor | Priority | App screens | Admin module | API endpoint |
|---|---|---|---|---|---|---|---|
| U1 | Welcome: language EN/AR/FR; Get started, Sign in, guest | SEED/NAV | App user | P0 | 1.1 Main | — | — |
| U2 | Sign up/sign in: Apple, Google, email OTP (real send/verify, resend, wrong code, expiry, errors) | SEED | App user | P0 | 1.2, 1.3, 1.4, 21.6 | Users | `/auth/social/`, `/auth/request-otp/`, `/auth/verify-otp/` |
| U3 | Consent + permissions stored with audit trail; notification/location prompts; postal fallback | SEED/BRIEF | App user | P0 | 1.5, 1.6, 1.7 | Users/ConsentLog | `/consents/` |
| U4 | Onboarding: 5 stages, destination, optional status, household (adult/child/student), max 3 priorities + pace, backend plan, plan-ready | SEED/BRIEF | App user | P0 | 2.1–2.9 | Tasks/Personalization | `/onboarding/household/`, `/plan/` |
| U5 | Home + Journey: next 3 actions, stage progress, 10 stages, locked tasks, member filter, move-stage homes | SEED/BRIEF | App user | P0 | 3.1–3.12, 16.x | Stages/Tasks | `/journey/`, `/plan/` |
| U6 | Tasks: 7-block template from CMS; per-member done; unlocks; snooze; dismiss; report outdated; checklist stored; province variants | SEED | App user | P0 | 4.x, 5.3–5.7 | Tasks/Blocks/Reports | `/tasks/<key>/`, `/plan/tasks/<key>/state/`, `/plan/checklist/...`, `/tasks/<key>/report/` |
| U7 | Nearby: API places, directions, hours, report a problem | SEED | App user | P1 | 5.1, 5.2, 9.3 | Locations | `/places/nearby/` |
| U8 | Reminders: push + local reminders, calendar entries, quiet hours, notification settings | SEED | App user | P1 | 5.5, 6.6–6.8 | — | `/plan/reminders/` |
| U9 | Family: add/edit/remove members; recalc before/after diff; life events; invite link to join household | SEED | App user | P0 | 6.1–6.4, 6.9, 6.10, 6.13, 6.15 | Users/Households | `/household/`, `/household/members/`, `/plan/recalculate/`, `/plan/changes/` |
| U10 | Search: tasks, places, guides; empty result | SEED | App user | P1 | 6.12, 21.10 | — | `/search/` |
| U11 | Help: directory, community groups, weekly check-in, "just today", crisis numbers, leave quickly | SEED | App user | P1 | 7.1–7.6, 21.4, 6.11 | Guides | `/public/guides/` (partial) |
| U12 | Explore: passes, places, events, offers, saved persisted, filters, city, sponsored rules | SEED | App user | P1 | 20.1–20.12, 23.x | Explore content | `/explore/`, `/plan/saved/` |
| U13 | Regulated jobs: occupation search, all-jobs index, pathways | SEED | App user | P1 | 4.13, 4.14, 22.x | Pathways | `/public/pathways/`, `/public/pathways/<key>/` |
| U14 | Account: edit profile, language, privacy toggles, export, sign out, pause/resume, delete, web delete page | SEED | App user | P0 | 8.1–8.12, 21.9 | Users | `/me/`, `/account/export/`, `/account/pause/`, `/account/delete/` |
| U15 | Guest, offline, error states: guest limits, offline mode, location denied, server error, failed sign-in/export/delete | SEED | App user | P1 | 9.1, 9.2, 9.4, 21.6–21.8 | — | — |
| U16 | Partners and legal: partner detail, how we choose, legal help | SEED | App user | P1 | 13.1–13.3 | Partners/Offers | `/offers/` (public via explore), content static |
| U17 | Content updated notice after official source changes | SEED | App user | P1 | 5.8 | Reports/Sources | No public content-update endpoint (gap) |

## Admin actions

| ID | Requirement | Source | Actor | Priority | App screens | Admin module | API endpoint |
|---|---|---|---|---|---|---|---|
| A1 | Login/logout/session expiry; roles super_admin/editor/reviewer enforced server-side; no hard-coded default passwords; staff invite flow | SEED | Admin | P0 | — | Login, Users | `/auth/admin-login/`, `/auth/logout/`, `/users/` |
| A2 | Users: list, search, open user (household/answers/progress), pause, delete, export; staff create/role/deactivate | SEED | Admin | P0 | — | Users | `/users/`, `/users/<id>/`, `/me/` |
| A3 | Stages: create/edit/order/publish/archive/translations | SEED | Admin | P0 | — | Stages | `/stages/`, `/stages/<key>/` |
| A4 | Tasks: create/edit/publish/draft/archive; 7 blocks reorder/edit/delete; checklist; why rules; province variants; official source + last-verified; preview; translations | SEED | Admin | P0 | — | Content Library | `/tasks-manage/...`, `/blocks/<id>/`, `/tasks-manage/<id>/blocks/`, `/tasks-manage/<id>/checklist/` |
| A5 (★) | Personalization rules builder: conditions to tasks/locks/order; test with sample profile and view plan | SEED | Admin | P1 | — | Personalization | Not implemented (blocker) |
| A6 | Locations/services: create/edit/delete with coordinates, category, hours, verification, linked tasks | SEED | Admin | P0 | — | Locations & Services | `/places/`, `/places/<id>/`, `/place-categories/` |
| A7 | Partners/sponsors: create/edit/activate/delete; offers create/edit; labels/order rules | SEED | Admin | P1 | — | Partners & Sponsors | `/partners/`, `/partners/<id>/`, `/offers/`, `/offers/<id>/` |
| A8 (★) | Explore content: places, events with dates, passes, offers | SEED | Admin | P1 | — | Guides, Events & Passes | `/events/`, `/passes/`, `/guides/`, `/places/` |
| A9 | Career pathways: create/edit/delete for 45 professions; source links; hide [confirm] | SEED | Admin | P1 | — | Career Pathways | `/pathways/`, `/pathways/<id>/` |
| A10 | Reports/content quality: queue, assign, verify, dismiss, link to task, source-monitor updates | SEED | Admin | P1 | — | Help & Support | `/ops/reports/`, `/ops/reports/<id>/status/`, `/ops/sources/` |
| A11 (★) | FAQ and content pages | SEED | Admin | P2 | — | Guides | `/guides/` (basic only) |
| A12 (★) | English, French, Arabic text management | SEED | Admin | P1 | — | Translations | Model exists; no admin/API endpoints (gap) |
| A13 (★) | Analytics with real numbers (users, onboarding completion, task completion, drop-off, aggregated partner clicks; no personal data) | SEED | Admin | P1 | — | Dashboard | `/dashboard/stats/` (partial; no drop-off/partner clicks) |
| A14 | Audit log with filter/export; settings app config/notification templates/feature flags | SEED | Admin | P1 | — | Audit & Settings | `/ops/audit/` (no filters/export/settings) |
| A15 | Dashboard KPIs from real data only | SEED | Admin | P0 | — | Dashboard | `/dashboard/stats/` |

## Cross-system workflows

| ID | Workflow | Priority |
|---|---|---|
| X1 | Sign up in app → user appears in admin | P0 |
| X2 | Onboarding answers → plan in app and visible in admin | P0 |
| X3 | Admin edits/publishes/drafts/archives task → app changes | P0 |
| X4 | Admin changes stage order → Journey changes | P1 |
| X5 | Admin adds place → Nearby/task map shows it | P1 |
| X6 | Admin activates/deactivates partner/offer → Explore/Help change; sponsored last | P1 |
| X7 | Admin adds pathway → occupation search finds it | P1 |
| X8 | App report outdated → admin queue → verify → content-updated notice | P1 |
| X9 | Done/snooze/dismiss survive restart and sync | P0 |
| X10 | Pause/delete/export → admin status, audit log, data removed | P0 |
| X11 | Language switch + RTL; admin translations appear | P1 |
| X12 | Permissions: no login blocked; editor/reviewer/super_admin limits | P0 |
| X13 | Admin changes personalization rule → test profile plan changes | P1 |
| X14 | Reminder is actually delivered | P1 |

## UNKNOWN / missing source items

Because the Quotation / Scope of Work is absent, the following cannot be verified against a client-approved baseline:
1. Exact contractual list/acceptance of the 45 regulated occupations and which are MVP vs Phase 2.
2. Which integrations are contractually Phase 1 (Apple/Google sign-in, APNs push delivery, PDF export, source monitor, analytics vendor) vs deferred.
3. SLA / performance / accessibility targets and supported OS versions.
4. Legal review wording/retention periods for privacy and deletion flows (design contains placeholders like `[confirm]`, counsel notes).
5. Client-approved admin features marked (★) (A5, A8, A11, A12, A13) and whether 45 pathways are required at launch.
6. Exact data-residency / hosting requirements for the live DO VPS vs Canadian hosting described in product principles.
