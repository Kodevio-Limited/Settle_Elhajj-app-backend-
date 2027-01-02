# Settle QA / Release Blockers

Updated: 2027-01-02 · main

## Completed in Phase 3 batch (live verified 2027-01-02)
- Admin RBAC, default password hint removal, password rotation, legacy superusers disabled
- PDF + JSON export endpoint and Flutter share-sheet export flow
- Translations admin/API + public language overlay (`?lang=fr/ar`) and public translations bundle
- Content-updated notices (admin + plan payload + seen endpoint) and source URL/last_verified backfill
- Source monitor command/API, reminder email worker service (`worker`)
- Rules builder API + dashboard page, analytics API + dashboard page, app settings/feature flags API + dashboard page
- Admin user detail household/progress modal; 45th P.Eng pathway added
- Evidence: `docs/reports/evidence/phase3_live_verification.txt`

Original QA baseline: 2026-12-31 · QA branch `fix/uat-critical`

## Environment / input blockers (cannot be fixed in code)
1. **`.env.qa` was missing** in the repo at QA start. URLs and super-admin credentials were supplied in the working session and QA accounts were generated locally (`.env.qa` is gitignored, secrets not printed/committed). `TEST_MAILBOX` remains `UNKNOWN`.
2. **Quotation / Statement of Work missing** from `docs/`. Contractual scope, SLA/performance targets, legal review wording, and exact 45th occupation list are UNKNOWN.
3. **SMTP not configured on live** and no test mailbox: live OTP send/verify/resend/expiry and app sign-up flow (U2/U3/X1) could not be end-to-end tested. `request-otp` returns 200, `dev_code` correctly absent because DEBUG=0.
4. **No Android device/emulator system image** installed in QA environment: live Flutter UI integration (U1–U17 mobile), screenshots, Android back/offline/text-scale/RTL device tests were NOT run. Only `flutter analyze`, 120 widget/unit tests and earlier APK build were run.
5. **Apple Sign-In / Google Sign-In credentials** not configured: `/auth/social/` returns 501 on live; cannot verify real provider flow.
6. **Live deployment must be updated** with this branch for fixes to take effect. All live evidence in `UAT_REPORT.md` reflects the currently deployed backend/dashboard before these fixes.

## Open product / feature gaps (not built yet)
- PDF account export (JSON-only).
- APNs/FCM push delivery worker (reminders stored; not delivered) → X14.
- Content-updated notices/public endpoint and source monitor → U17/X8.
- Translation management API/UI and admin-blocks translations → PR-09/A12/X11.
- Personalization rules builder + sample-profile plan tester → A5/X13.
- Staff invite flow (currently direct password create; password now required server-side).
- Task preview UI (API added, UI button not built).
- Analytics for onboarding completion/drop-off/partner clicks → A13.
- Audit filter/export, app settings/feature flags, notification templates → A14.
- FAQ/content pages with block management → A11.
- Individual admin UI fields for place hours/coord verification, event start/end dates, task rule/applies_to, source URL/last-verified (API fixes added; UI fields still missing).
- Sponsored offer sorting/ordering not verified in mobile UI (API filters partner active after fix).
- Flutter production still contains bundled design fallback data for offline/static screens (help, curated explore tiles, province variants, occupation search) — PR-14 requires removing mock fallbacks from production build.
- 45 regulated pathways requirement vs 44 seeded pathways (and static app has 33); confirm exact list with client.
- Seed content official sources lack URL and last_verified dates (PR-13).
- Content updated reports are currently appended to DB; QA report rows cannot be deleted via API (soft archive not applicable) — cleanup limitation.
