# Settle — Backend, Admin Dashboard & Mobile App

This repository contains the three parts of Settle:

| Folder | What it is | Default local URL |
|---|---|---|
| `settle_backend/` | Django 5 + DRF API (mobile + admin) | http://localhost:8001 |
| `settle_dashboard/` | Next.js 15 admin dashboard | http://localhost:3000 |
| `../settle_app/` | Flutter mobile app | talks to the API |

## Quick start (Docker Compose)

From this `Settle/` folder:

```bash
docker compose up -d --build
```

On first start the backend entrypoint automatically:

1. waits for PostgreSQL,
2. runs Django migrations,
3. collects static files,
4. seeds the baseline content **only if no stages exist yet** (`seed_settle --if-empty`),
5. creates the initial dashboard super admin.

Then open the dashboard at <http://localhost:3000> and sign in with:

- **Email:** `admin@settle.ca`
- **Password:** `SettleAdmin2026!`

> Change `DJANGO_SUPERUSER_EMAIL` / `DJANGO_SUPERUSER_PASSWORD` in `settle_backend/.env`
> before hosting this anywhere public.

To reload seed content manually (safe, updates by key):

```bash
docker compose exec web python manage.py seed_settle
# wipe content tables first (does not delete app users):
docker compose exec web python manage.py seed_settle --reset
```

### Ports

| Service | Host port | Override with |
|---|---|---|
| Django API | `8001` | `WEB_PORT` in `settle_backend/.env` |
| PostgreSQL | `5433` | `DB_PORT` |
| Dashboard | `3000` | `DASHBOARD_PORT` env var |

## Mobile app

See `../settle_app/README.md` for Flutter run instructions, including how to point the
app at the local or hosted API (`--dart-define=API_BASE_URL=...`).

- Android emulator default: `http://10.0.2.2:8001/api/v1`
- iOS simulator / desktop default: `http://127.0.0.1:8001/api/v1`
- Run with the bundled design sample data only: add `--dart-define=DEMO=true`
