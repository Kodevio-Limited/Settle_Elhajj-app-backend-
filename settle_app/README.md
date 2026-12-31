# Settle Mobile App (Flutter)

Settle is a newcomer settlement guide for Canada. This Flutter app talks to the
Django API in `../Settle/settle_backend`.

## Run against the backend

Start the backend + dashboard first (`cd ../Settle && docker compose up -d --build`).

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://<your-host>:8001/api/v1
```

Defaults when `API_BASE_URL` is omitted:

| Platform | Default API URL |
|---|---|
| Android emulator | `http://10.0.2.2:8001/api/v1` |
| iOS simulator / desktop | `http://127.0.0.1:8001/api/v1` |

Use your machine's LAN IP for a physical phone (e.g. `http://192.168.1.20:8001/api/v1`).
Cleartext HTTP is enabled for local development; use HTTPS in production.

### Sign-in in development

Email OTP is passwordless. With `DJANGO_DEBUG=1` the API returns `dev_code` so the
app shows the code under the email on the verification screen (and the backend
prints the email to its container logs). Configure SMTP in production.

### Demo mode

`flutter run --dart-define=DEMO=true` keeps the bundled design sample data and
skips all backend calls (useful for design review without a server). Normal builds
start with a clean household (no demo persona), load live content and cache the
user's plan/progress locally.

## What is wired to the backend

- Email OTP sign-up / sign-in / sign-out; profile name; consent log.
- Onboarding household → backend rules engine → personal plan (per-member,
  dependencies, province variants, pre-arrival rules, student-only tasks).
- Journey, stages and task detail content from the dashboard (including blocks,
  checklists, nearby published offices, official sources and reports).
- Task actions: done (per member/date), undo, snooze (creates reminder), not for
  me, checklist ticks; pending updates are queued locally when offline and flushed
  on reconnect.
- Explore lists/details mapped from backend places/events/passes/offers.
- Nearby service offices, search, paths, guides, saved items, reminders.
- Data export, account pause/resume and account deletion purge.
- Local persistence (SharedPreferences) for auth, onboarding answers, task
  progress, checklist ticks, saved items, calendar/reminders and language.

## Tests

```bash
flutter analyze
flutter test
```

- 117 existing design/navigation tests run against the bundled data (test mode
  never hits the network or writes to disk).
- `test/integration/backend_sync_test.dart` exercises backend mapping/sync with a
  fake API service.

## Known gaps / notes for launch

- Sign in with Apple / Google buttons show a message until provider credentials and
  backend token verification are configured (`/auth/social/` returns 501 by default).
- Nearby offices seeded as draft must be published in the dashboard before they
  appear (this is intentional: no unverified sample offices shown as real).
- Push notifications are still local/planned; the server stores reminders for the
  app but there is no APNs/FCM delivery worker yet.
- Export is JSON only (PDF generation is not implemented).
- Arabic/RTL support exists for key screens but full translation of live backend
  content depends on the `Translation` content workflow.
- Analytics stays off unless the user opts in; no analytics SDK is bundled.
