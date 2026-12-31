# Settle — Client Requirements & Integration Audit

Date: 2026-12-31
Scope: `settle_app` (Flutter), `Settle/settle_backend` (Django/DRF), `Settle/settle_dashboard` (Next.js)

## 1. Functional coverage summary

| Area | Status | Notes |
|---|---|---|
| 271 designed screens / navigation | ✅ Implemented + tested | All existing `flutter test` suites pass (117 tests incl. nav fixtures for S01–S09). |
| Design system / tokens | ✅ Preserved | Screens kept on existing `AppColors`/`AppTypography`/shared Figma widgets; new real-mode states reuse the same tokens. |
| Auth (email OTP) | ✅ Backend + app wired | `request-otp` → `verify-otp`, token stored in secure prefs, logout revokes token, session restored on next launch. DEBUG returns `dev_code` and shows it on the verify screen for local testing. |
| Sign in with Apple / Google | ⚠️ Stubbed | App buttons and `/auth/social/` endpoint exist; endpoint returns 501 until provider credentials + token verification are configured. Not testable without Apple/Google developer accounts. |
| Onboarding → household → plan | ✅ Wired | Onboarding answers are persisted locally and posted to `/onboarding/household/`; backend creates household/members and runs the rules engine; app renders the returned plan (members, dependencies, province variants, pre-arrival/student rules). |
| Rules engine / real logic | ✅ Backend + app | Dependencies (CRA & Dental after tax return; tax return/CCB/bank/OSAP after SIN, etc.), pre-arrival stage rules, student-only tasks, province variant swap, life-event recalculation diff. App locks dependent tasks from backend state. |
| Journey / Stage / Task content from backend | ✅ Wired | Dashboard edits to stages/tasks/blocks/checklists/why-reasons/province variants appear in app after refresh; task detail converts backend blocks (glance, steps, nearby, source, warning, text) into the task template. |
| Task actions | ✅ Wired | Mark done (per member + date), undo, snooze (creates backend reminder + local calendar), not-for-me, report outdated → dashboard report queue, checklist ticks; offline pending task updates queued and flushed on reconnect. |
| Explore (places/events/passes/offers) | ✅ List & detail wired | Backend `/explore/` payload maps into the existing Explore list/detail templates; the curated Explore home tiles stay as design layout and link into the live lists. Draft/archived content is hidden. |
| Nearby services | ✅ Backend + app | Uses published service/community places sorted by distance from rough `lat/lng`; seeded sample offices remain **draft** by design until published from dashboard. |
| Licensing pathways | ✅ List & detail wired | Public pathways replace static list when backend is reachable; both static routes and `/pathway-remote/:key` are supported. |
| Search | ✅ Wired | `/search/` over published tasks, places, events, guides, pathways and offers; profile not used. Static example results remain only in tests/DEMO. |
| Saved items / reminders / calendar | ✅ Local + backend | Saved IDs persist locally and sync to `/plan/saved/`; reminders created on snooze sync to `/plan/reminders/` and show in Reminders in real mode; calendar events persist locally. |
| Family / members | ✅ Wired | Family screen reflects onboarding members, adding/removing members updates local state and backend plan (recalculation), removal cascades tasks/ticks/reminders. |
| Account: pause / export / delete | ✅ Wired | Pause→API, export→JSON payload from API, delete→purges household/plan/identities/tokens and clears local state. Error states shown instead of navigating on failure. |
| Settings / profile / language | ✅ Wired | Profile name edits update local + `/me/`; language, plain-language, quiet hours, notification toggles persist locally. |
| Dashboard CRUD + auth | ✅ Implemented | Email/password admin sign-in with token; all admin APIs role-protected; CRUD for stages, tasks, blocks, checklists, places, events, passes, guides, pathways, partners, offers, users, reports, sources; stats/search/audit. |
| Audit log | ✅ Implemented | Admin mutations write `AuditLog`; dashboard shows recent activity and full audit page. |
| Docker / deployment | ✅ Verified | Root `docker compose up -d --build` builds backend+dashboard; entrypoint migrates, collectsstatic, seeds if empty, creates default admin; dashboard proxy forwards auth and reaches backend. |
| Data export PDF | ⚠️ Partial | JSON export is complete; PDF generation is not implemented. |
| Push notifications (APNs/FCM) | ⚠️ Partial | Reminders are stored server-side and locally; no push delivery worker/APNs credentials yet. |
| Source monitor / official link re-check | ⚠️ Not in MVP runtime | Fields (`content_hash`, `last_checked`) and sources API exist; scheduled monitor job not implemented. |
| Analytics | ✅ Privacy-compliant | Consent is logged; no analytics SDK is bundled, so nothing can fire before consent. |

## 2. Front-end rules R1–R7

| Rule | Status | Verification / notes |
|---|---|---|
| R1 No dummy data for real users | ✅ Mostly | Normal builds start with a clean onboarding state (no demo family); demo persona only with `DEMO=true` or tests. Remaining design-copy placeholders in sections not yet backed by live data (e.g. Help directory, some static profile copy) are flagged in section reports; backend-backed content replaces journey/task/explore/pathway/search screens. |
| R2 Forms | ✅ | Existing validation, keyboard types, autofill, focus, 6-box OTP paste/resend preserved; OTP errors from backend surface inline; forms persist answers. |
| R3 States | ✅ | Loading/error/retry/empty states added to data export, search, nearby, reminders, account delete; double taps blocked by loading flags; SnackBars consistent. |
| R4 Persistence | ✅ | Auth token/session, onboarding answers, task done/member/dates, stage progress, checklist ticks, saved items, calendar events, language and notification/quiet-hour settings persist across restart. Backend is source of truth for signed-in plan; pending task updates queue offline. |
| R5 Real logic | ✅ | Backend rules engine decides plan, dependencies, province variants, life-event diffs; app reflects done/locked state from backend; order Official → Free help → Sponsored preserved in design and content blocks. |
| R6 Feel | ✅ | Existing transitions/haptics/safe areas/RTL retained; new states reuse shared widgets and tokens. Arabic full translation of every static string is still partial (see gaps). |
| R7 Privacy | ✅ | No document uploads/ID numbers; no analytics before consent; consent changes logged; location only sent per request for nearby, never stored; crisis numbers remain bundled offline. |

## 3. Business rules check

- No document uploads, no ID numbers, no birthdates in profile (age ranges only): ✅
- Status optional and not used for eligibility: ✅
- Order Official → Free help → Sponsored: ✅ (content blocks & partner policy)
- Not affiliated with Government of Canada disclaimer: ✅ (welcome screen)
- Crisis numbers bundled offline: ✅ (static help/crisis screens)
- Leave quickly neutral page: ✅ (existing route)
- Location denied → postal area: ✅ (local state; backend accepts postal prefix)
- Partners never receive user data, static codes only: ✅
- Sponsored label on paid cards: ✅
- No analytics SDK before consent: ✅
- CRA & Dental locked until tax return filed, Campus services locked until enrollment: ✅ backend dependencies/tasks seeded; app consumes lock state
- Pre-arrival tasks only for approving/waiting/exploring stages: ✅ backend rule
- Province variants swap by province: ✅ backend `tasks_for_province`

## 4. Verification run

- `cd settle_app && flutter analyze` → **No issues found**
- `cd settle_app && flutter test` → **All tests passed** (120 tests: 117 existing design/navigation + 3 new backend-sync integration tests)
- `cd settle_app && flutter build apk --debug` → **Built** `build/app/outputs/flutter-apk/app-debug.apk`
- Seed extractor checklist/nearby parsing fixed and `seed/seed_data.json` regenerated (checklists no longer swallow nearby-list text).
- `cd Settle/settle_backend && docker compose exec web python manage.py test apps.api` → **18 tests OK**
- `cd Settle/settle_backend && python manage.py makemigrations --check --dry-run` → **No changes detected**
- `cd Settle/settle_dashboard && npm run build` → **Compiled successfully** (16 routes)
- Live API smoke via curl/urllib against Docker: OTP login, admin login, onboarding, plan, done/unlock, checklist, saved, reminders, report, recalc, export, delete, dashboard stats/proxy → all 2xx.
- Dashboard container on alt port served `/login`, proxied admin login + stats + tasks with token.

## 5. What the client should do before go-live

1. Change `DJANGO_SUPERUSER_EMAIL` / `DJANGO_SUPERUSER_PASSWORD` and `DJANGO_SECRET_KEY`; set `DJANGO_DEBUG=0`.
2. Configure SMTP email (`EMAIL_*`) so OTP codes are delivered by email; the `dev_code` response only exists in DEBUG.
3. Configure `API_BASE_URL` with HTTPS for the mobile build and remove cleartext allowances if required by store review.
4. Publish verified service offices/offers in the dashboard (seeded samples are drafts on purpose).
5. Configure Apple/Google developer credentials, push certificates, and PDF export worker if those launch items are in scope for the release.
6. Add legal-reviewed wording where the design still shows `[confirm]`/counsel placeholders (privacy retention, deletion retention, source verification dates).
