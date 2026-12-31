# Settle Dashboard

Next.js 15 admin dashboard for Settle content, partners, users and operations.

## Run

```bash
npm install
npm run dev
```

Open <http://localhost:3000> and sign in with the seeded admin account
(`admin@settle.ca` / `SettleAdmin2026!` by default — override with
`DJANGO_SUPERUSER_EMAIL` / `DJANGO_SUPERUSER_PASSWORD` on the backend).

For Docker, use the repo root `../docker-compose.yml`; the dashboard proxies
`/api/backend/*` to `INTERNAL_BACKEND_URL` (defaults to `http://127.0.0.1:8001`
in dev and `http://web:8000` in the compose network) and forwards the admin token.

## What you can manage

- **Dashboard** — live counts (users, journeys, tasks completed, published tasks), journey stage distribution and recent audit activity.
- **Users** — app users vs admin staff, create/deactivate staff, assign roles (`super_admin`, `editor`, `reviewer`).
- **Stages** — create/edit/reorder journey stages and streams.
- **Personalization (Screens)** — inspect the layout sections configured for Home/Journey/Explore/Help/Me.
- **Content Library** — tasks, checklist items, "why you're seeing this" reasons, content blocks, publish/unpublish/archive.
- **Locations & Services** — service offices, explore places, community places; edit coordinates/status and link places to tasks; publish seeded offices to make them visible in the app's nearby list.
- **Guides, Events & Passes** — create/publish/archive Explore events, free passes and help guides.
- **Partners & Sponsors** — partners, activation state, sponsored offers and publish toggle, static codes.
- **Career Pathways** — regulated professions, regulators and pathway status.
- **Help & Support (Reports)** — content reports submitted from the mobile "Report outdated info" flow, plus official sources.
- **Audit & Settings** — admin audit log (every mutation includes admin, action, entity).
- **Admin Guide** — built-in reference page.

## Production build

```bash
npm run build
npm start
```
