# Settle Backend

Django 5 + Django REST Framework + PostgreSQL API for the Settle mobile app and admin dashboard.

## Run with Docker Compose

1. Copy `.env.example` to `.env` and adjust settings.
2. From this directory:

   ```sh
   docker compose up -d --build
   docker compose exec web python manage.py seed_settle   # first run only (also done automatically)
   ```

API base: `http://localhost:8001/api/v1/` · Django admin: `http://localhost:8001/admin/`

The entrypoint runs migrations, collects static files and calls `seed_settle --if-empty`
on start. Seeding creates the default dashboard admin from `DJANGO_SUPERUSER_EMAIL` /
`DJANGO_SUPERUSER_PASSWORD` (defaults `admin@settle.ca` / `SettleAdmin2026!`).

## API overview

### Auth & account (mobile)
| Method | Endpoint | Purpose |
|---|---|---|
| POST | `/auth/request-otp/` | Send a 6-digit email code (in DEBUG the code is returned as `dev_code` and printed to email console backend) |
| POST | `/auth/verify-otp/` | Verify code → returns `token`, `user`, `household` |
| POST | `/auth/social/` | Apple/Google sign-in hook (returns 501 until provider credentials are configured; set `ALLOW_UNVERIFIED_SOCIAL=1` only for local dev) |
| POST | `/auth/admin-login/` | Dashboard email/password sign-in (admin roles only) |
| POST | `/auth/logout/` | Delete current token |
| GET/PATCH | `/me/` | Profile, household summary, recent consents |
| GET/POST | `/consents/` | Log consent changes (terms, email, push, location, analytics) |

### Public content (mobile, no auth)
| Method | Endpoint | Purpose |
|---|---|---|
| GET | `/journey/?province=ON` | Published stages + tasks |
| GET | `/tasks/<key>/?province=ON&lat=&lng=` | Task detail, blocks, checklist, published nearby offices |
| POST | `/tasks/<key>/report/` | Report outdated info → dashboard review queue |
| GET | `/explore/`, `/explore/places/`, `/explore/events/`, `/explore/passes/`, `/explore/offers/` | Explore content (published only) |
| GET | `/places/nearby/?lat=&lng=&category=` | Published service offices sorted by distance |
| GET | `/public/pathways/`, `/public/pathways/<key>/` | Licensing pathways |
| GET | `/public/guides/`, `/public/guides/<key>/` | Guides (privacy, help, etc.) |
| GET | `/search/?q=&province=ON` | Search tasks, places, events, guides, pathways, offers |
| GET | `/public/layout/<screen>/` | Layout sections for main screens |
| GET | `/content/version/` | Content fingerprint |

### Onboarding & personal plan
| Method | Endpoint | Purpose |
|---|---|---|
| POST | `/onboarding/household/` | Create/update household from onboarding & build plan (guest token allowed) |
| GET/PATCH | `/household/` | Household + members; PATCH recalculates plan |
| GET/POST | `/household/members/` | List/add member (recalculates) |
| GET/PATCH/DELETE | `/household/members/<id>/` | Member detail / update / remove |
| GET | `/plan/` | Personal plan grouped by stage with per-member state + dependencies |
| POST | `/plan/tasks/<key>/state/` | Set `todo` / `done` / `snoozed` / `not_for_me` for a member (or all) |
| GET | `/plan/checklist/` | Checklist items + ticks |
| POST | `/plan/checklist/<item_id>/tick/` | Tick/untick a checklist item |
| GET/POST | `/plan/reminders/` | List/create reminders |
| PATCH/DELETE | `/plan/reminders/<id>/` | Update/delete reminder |
| GET/POST | `/plan/saved/` | List/save a place, event, pass or offer |
| DELETE | `/plan/saved/<id>/` | Remove a saved item |
| POST | `/plan/recalculate/` | Life event → rerun rules & return added/removed diff |
| GET | `/plan/changes/` | Recent plan change history |
| GET/POST | `/account/export/` | Download all personal data (JSON) |
| POST | `/account/pause/` | Pause/resume reminders |
| POST | `/account/delete/` | Purge account & plan, revoke sessions/tokens |

### Admin dashboard (requires `Authorization: Token <admin token>`)
- `/dashboard/stats/`, `/dashboard/search/`
- `/stages/`, `/stages/<key>/`
- `/tasks-manage/`, `/tasks-manage/<id>/`, `/tasks-manage/<id>/status/`, `/tasks-manage/<id>/blocks/`, `/tasks-manage/<id>/checklist/...`
- `/block-types/`, `/blocks/<block_id>/`
- `/places/`, `/places/<id>/`, `/place-categories/`, `/provinces/`, `/cities/`
- `/events/`, `/events/<id>/`, `/passes/`, `/passes/<id>/`, `/guides/`, `/guides/<id>/`
- `/pathways/`, `/pathways/<id>/`
- `/partners/`, `/partners/<id>/`, `/offers/`, `/offers/<id>/`
- `/screens/`, `/users/`, `/users/<id>/`
- `/ops/reports/`, `/ops/reports/<id>/status/`, `/ops/sources/`, `/ops/audit/`

All mutations write an `AuditLog` row visible on the dashboard **Audit & Settings** page.
"Delete" actions archive content (`status=archived`) so the mobile app stops seeing it while history stays in the database.

## Local development without Docker

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
DB_ENGINE=sqlite3 python manage.py migrate
DB_ENGINE=sqlite3 python manage.py seed_settle
DB_ENGINE=sqlite3 python manage.py runserver 0.0.0.0:8001
```

## Tests

```bash
docker compose exec web python manage.py test apps.api
```

## Notes / production checklist
- Set `DJANGO_DEBUG=0`, real `DJANGO_SECRET_KEY`, restricted `DJANGO_ALLOWED_HOSTS`, HTTPS, and SMTP email vars (`EMAIL_BACKEND=django.core.mail.backends.smtp.EmailBackend`, `EMAIL_HOST`, ...) so OTP codes are emailed instead of returned in the response.
- Apple/Google sign-in endpoints are stubbed until provider credentials/token verification are configured.
- Seeded service offices and offers are intentionally `draft` (design sample data). Publish them from the dashboard before they appear in the app.
- The source monitor / push notification sender / PDF export worker are not yet implemented; reminders are stored and returned to the app, export is JSON.
