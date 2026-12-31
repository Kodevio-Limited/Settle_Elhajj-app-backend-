# Settle — Backend, Admin Dashboard & Mobile App

| Folder | What it is |
|---|---|
| `settle_backend/` | Django 5 + DRF API (mobile + admin) |
| `settle_dashboard/` | Next.js 15 admin dashboard |
| `../settle_app/` | Flutter mobile app (talks to the API) |

## Deploy on Dokploy (single compose stack)

The root `docker-compose.yml` is a **Dokploy-ready** stack: Postgres + one-shot
migration/seed job + Django (Gunicorn behind Traefik) + Next.js dashboard.

Traefik labels automatically expose:

| Service | Env var | Default domain |
|---|---|---|
| Dashboard | `DASHBOARD_DOMAIN` | `https://settle.kodevio.com` |
| API + `/admin/` | `BACKEND_DOMAIN` | `https://settlebackend.kodevio.com` |

### Before deploying
1. Create DNS **A records** for both domains pointing to the VPS IP.
2. Push this repo to GitHub.
3. In Dokploy create a **Docker Compose** service pointing at this repo, with
   **Compose Path = `Settle/docker-compose.yml`**.
4. Add environment variables in Dokploy (see `Settle/.env.example`):

```env
DASHBOARD_DOMAIN=settle.kodevio.com
BACKEND_DOMAIN=settlebackend.kodevio.com

SECRET_KEY=<long-random-secret>
POSTGRES_DB=settle
POSTGRES_USER=settle
POSTGRES_PASSWORD=<strong-db-password>

DJANGO_SUPERUSER_EMAIL=admin@settle.ca
DJANGO_SUPERUSER_PASSWORD=<strong-admin-password>

ALLOWED_HOSTS=settlebackend.kodevio.com,settle.kodevio.com,localhost,127.0.0.1,settle-backend,backend
CORS_ALLOW_ALL_ORIGINS=0
CORS_ALLOWED_ORIGINS=https://settle.kodevio.com
CSRF_TRUSTED_ORIGINS=https://settle.kodevio.com,https://settlebackend.kodevio.com

# Required in production so OTP login codes are actually emailed
EMAIL_BACKEND=django.core.mail.backends.smtp.EmailBackend
EMAIL_HOST=smtp.yourprovider.com
EMAIL_PORT=587
EMAIL_HOST_USER=<smtp-user>
EMAIL_HOST_PASSWORD=<smtp-password>
EMAIL_USE_TLS=1
DEFAULT_FROM_EMAIL=no-reply@settle.kodevio.com
```

If you change the domains from the defaults, also update `ALLOWED_HOSTS`,
`CORS_ALLOWED_ORIGINS` and `CSRF_TRUSTED_ORIGINS`.

### What Dokploy does automatically
- `db` (Postgres) is internal only, data on `postgres_data` volume.
- `migrate` one-shot runs migrations, `collectstatic`, and `seed_settle --if-empty`
  (creates content + dashboard admin on first deploy).
- `backend` runs Gunicorn, serves `/admin/` static files via WhiteNoise, health at
  `/api/health/`.
- `dashboard` runs Next.js, health at `/api/health`, proxies `/api/backend/*` to
  `http://backend:8000`.
- Traefik routes both public domains and handles Let's Encrypt HTTPS.
- NEVER delete the `postgres_data`, `media_data` or `staticfiles_data` volumes
  unless you intend to wipe data.

First login after deploy: `DJANGO_SUPERUSER_EMAIL` / `DJANGO_SUPERUSER_PASSWORD`.

## Local development (without Dokploy)

Use the local compose file inside the backend folder (exposes ports and reads
`settle_backend/.env`):

```bash
cd settle_backend
cp .env.example .env
# edit .env if needed
docker compose up -d --build
```

- API: http://localhost:8001/api/v1/
- Django admin: http://localhost:8001/admin/
- Dashboard: http://localhost:3000 (sign in with `DJANGO_SUPERUSER_EMAIL` / `DJANGO_SUPERUSER_PASSWORD`, defaults `admin@settle.ca` / `SettleAdmin2026!`)
- Seed manually: `docker compose exec web python manage.py seed_settle`

For local development set `DJANGO_DEBUG=1` in `settle_backend/.env` so OTP codes
are returned as `dev_code` (visible on the verify screen) instead of requiring
SMTP.

## Mobile app

See `../settle_app/README.md` — pass the API URL at build/run time:

```bash
flutter run --dart-define=API_BASE_URL=https://settlebackend.kodevio.com/api/v1
```

For release:

```bash
flutter build appbundle --release --dart-define=API_BASE_URL=https://settlebackend.kodevio.com/api/v1
```

`--dart-define=DEMO=true` runs the bundled design sample data without calling the API.
