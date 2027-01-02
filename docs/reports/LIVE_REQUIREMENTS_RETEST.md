# Live Requirements Retest — 2027-01-02

Targets: `https://settlebackend.kodevio.com` and `https://settle.kodevio.com` (main auto-deployed).
QA data policy: QA- prefixed records only; QA staff accounts deactivated; QA reports dismissed; QA content archived/soft-deleted.

## Results

| Test suite | Result | Evidence |
|---|---|---|
| Core API / cross-system suite | **55 PASS, 1 BLOCKED, 1 FAIL** (57) | `docs/reports/evidence/live_requirements_api_final.txt` + `api_uat_results.json` |
| Extended Phase 3 features suite | **17 PASS / 17** | `docs/reports/evidence/live_extended_test.txt` + `live_extended_results.json` |
| Admin UI Playwright suite | **23 PASS / 23** | `docs/reports/evidence/live_admin_ui_final.txt` + `admin_ui_results.json` + screenshots |
| Flutter local analyze/tests | analyze clean; 124 tests pass | earlier logs |

## Requirement status from live URL testing

### Pass (live evidence)
- Health, public journey/stages/tasks, search, explore, guides, 45 pathways.
- Auth protection (401 without token), admin login, rotated password, default-password hint removed.
- Server-side RBAC: editor blocked from `/users/` (403), reviewer blocked from creating tasks (403), reviewer read-only (200).
- OTP request accepted, wrong OTP rejected 400; real delivery not tested (no mailbox/SMTP).
- Admin task CRUD + blocks + checklist + why + lifecycle (publish/draft/archive visible/hidden in app).
- Task rule/applies_to editing + preview endpoint; stage create/order reflected in Journey.
- Place create/publish/nearby/draft hidden + hours/coord_verified.
- Partner create/deactivate hides offers in Explore; offer create/publish/unpublish.
- Event start/end dates; pass/guide create; pathway create + search.
- Report create -> admin queue -> status update; content-updated notice -> plan -> seen cleared.
- Account onboarding -> plan; consents stored; JSON export + readable PDF export; pause; delete purge + token revoked + audit log.
- Admin user detail includes household + plan progress; analytics/settings/notices/translations/rules endpoints.
- Translation admin CRUD + `?lang=fr` public overlay + English fallback + public translation bundle.
- Rules builder condition changes generated sample plan.
- PDF export valid `%PDF`; source metadata URL + last_verified on all 117 sources.
- Admin UI all pages load (dashboard, users, stages, tasks, locations, guides, partners, pathways, screens, reports, audit, guide, analytics, rules, translations, settings); header search works; KPIs real; no console errors.
- Audit log filtering + CSV export.

### Not passed / not tested
1. **Apple / Google sign-in** — `/auth/social/` returns **501 Not implemented** (live FAIL; credentials/config missing). Cannot fake.
2. **Real OTP email delivery / verify / resend / expiry** — **BLOCKED**: no SMTP configured and `TEST_MAILBOX=UNKNOWN`. Request accepted and wrong-code rejection verified.
3. **Mobile app live E2E** — not executed on device/emulator (no AVD/system image, no SMTP). Flutter analyze + 124 unit/widget tests pass locally; live backend API consumed by app is verified.
4. **Full 271-screen completion** — still Partial/Stub/Missing per `docs/COMPLETION_MATRIX.md` (125 ContentScreen stubs, 14 missing routes, localization/demo fallback work). Admin/backend features closed, mobile UI completeness not.
5. **Push notifications APNs/FCM** — email reminder worker built; push provider credentials/worker not built; not tested live.
6. **Translations in mobile UI** — backend/admin ready; app screens not all wired/localized.

## Cleanup
- QA staff accounts: 0 active (deactivated).
- QA reports: dismissed.
- QA content (tasks/stages/places/partners/offers/pathways/events/passes/guides): archived/soft-deleted (API has no hard delete).

## Verdict
Backend + dashboard live requirements tested: **strong pass** on implemented features (95/97 API checks, 23/23 UI), with Apple/Google and SMTP/OTP delivery blocked by missing external credentials. Overall product remains **NO-GO for full production** until mobile completion/localization/device testing and those credentials are done.
