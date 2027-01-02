// Live admin UI checks (Playwright). Secrets are read from .env.qa and never printed.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../../..');
const env = {};
for (const line of fs.readFileSync(path.join(root, '.env.qa'), 'utf8').split('\n')) {
  if (line.includes('=') && !line.trim().startsWith('#')) {
    const i = line.indexOf('=');
    env[line.slice(0, i).trim()] = line.slice(i + 1).trim();
  }
}
const DASH = env.DASHBOARD_URL;
const API = env.BACKEND_URL;
const results = [];
const add = (id, name, status, detail) => {
  results.push({ id, name, status, detail });
  console.log(`[${status}] ${id} ${name}: ${detail}`);
};

const browser = await chromium.launch({
  executablePath: '/usr/bin/chromium',
  headless: true,
  args: ['--no-sandbox', '--disable-dev-shm-usage'],
});
const context = await browser.newContext({ viewport: { width: 1440, height: 900 } });
const page = await context.newPage();
const consoleErrors = [];
page.on('console', (m) => { if (m.type() === 'error') consoleErrors.push(m.text().slice(0, 200)); });
page.on('pageerror', (e) => consoleErrors.push('pageerror: ' + String(e).slice(0, 200)));

try {
  // Logged-out protection
  await page.goto(DASH + '/', { waitUntil: 'networkidle' });
  await page.waitForTimeout(1200);
  const loggedOutUrl = page.url();
  add('A1/logged_out_redirect', 'Logged-out visit redirects to /login', loggedOutUrl.includes('/login') ? 'PASS' : 'FAIL', loggedOutUrl.replace(DASH, ''));
  await page.goto(DASH + '/tasks', { waitUntil: 'networkidle' });
  await page.waitForTimeout(1200);
  add('A1/logged_out_blocked', 'Logged-out /tasks redirects to /login', page.url().includes('/login') ? 'PASS' : 'FAIL', page.url().replace(DASH, ''));

  // Login page content check: hardcoded default credentials hint should not be present
  await page.goto(DASH + '/login', { waitUntil: 'networkidle' });
  const loginBody = await page.locator('body').innerText();
  const hasDefaultHint = loginBody.includes('Default seeded account');
  add('A1/login_hint', 'Login page has no hardcoded default password', hasDefaultHint ? 'FAIL' : 'PASS',
    hasDefaultHint ? 'Login page displays default credentials hint' : 'No default hint shown');

  // Login as super admin via UI
  await page.fill('input[type="email"]', env.QA_SUPER_EMAIL);
  await page.fill('input[type="password"]', env.QA_SUPER_PASSWORD);
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => !u.pathname.startsWith('/login'), { timeout: 20000 }).catch(() => {});
  await page.waitForLoadState('networkidle').catch(() => {});
  await page.waitForTimeout(1000);
  const afterLoginUrl = page.url();
  add('A1/ui_login', 'Super admin UI login', afterLoginUrl.includes('/login') ? 'FAIL' : 'PASS', afterLoginUrl.replace(DASH, '') || '/');

  if (!afterLoginUrl.includes('/login')) {
    // API stats compare against displayed KPI numbers
    const statsRes = await page.evaluate(async () => {
      const token = localStorage.getItem('settle_admin_token');
      const r = await fetch('/api/backend/dashboard/stats', { headers: { Authorization: 'Token ' + token } });
      return r.ok ? r.json() : null;
    });
    const stats = statsRes?.stats || {};
    const homeText = await page.locator('main').innerText();
    const kpiOk = homeText.includes(String(stats.registered_users)) && homeText.includes(String(stats.active_journeys)) &&
      homeText.includes(String(stats.tasks_completed)) && homeText.includes(String(stats.published_tasks));
    add('A15/kpis_ui', 'Dashboard KPI cards show real backend numbers', kpiOk ? 'PASS' : 'FAIL',
      `users=${stats.registered_users} active=${stats.active_journeys} completed=${stats.tasks_completed} published=${stats.published_tasks}`);
    add('PR-14/fake_kpi_ui', 'No fake fallback KPI numbers in production UI', homeText.includes('1,250') || homeText.includes('946 active') ? 'FAIL' : 'PASS',
      homeText.includes('1,250') ? 'Found old 1,250 fallback' : 'No known fake fallback values found');
    await page.screenshot({ path: path.join(root, 'docs/reports/evidence/screenshots/admin_dashboard.png'), fullPage: true });

    const pages = [
      ['/users', 'Users'], ['/stages', 'Stages'], ['/tasks', 'Tasks'], ['/locations', 'Locations'],
      ['/guides', 'Guides'], ['/partners', 'Partners'], ['/pathways', 'Pathways'],
      ['/screens', 'Screens'], ['/reports', 'Reports'], ['/audit', 'Audit'], ['/guide', 'Guide'], ['/analytics', 'Analytics'], ['/rules', 'Rules'], ['/translations', 'Translations'], ['/settings', 'App Settings'],
    ];
    for (const [route, label] of pages) {
      await page.goto(DASH + route, { waitUntil: 'networkidle' }).catch(() => {});
      await page.waitForTimeout(700);
      const txt = await page.locator('body').innerText();
      const bad = /Failed to|Application error|404|This page could not be found|Something went wrong/i.test(txt);
      const ok = !bad && txt.length > 80 && !page.url().includes('/login');
      add(`A/UI${route}`, `Admin page ${label} loads`, ok ? 'PASS' : 'FAIL', bad ? 'Error text on page' : `url=${page.url().replace(DASH, '')}`);
      if (route === '/tasks' || route === '/locations' || route === '/guides') {
        await page.screenshot({ path: path.join(root, `docs/reports/evidence/screenshots/admin${route.replace('/', '_')}.png`), fullPage: false });
      }
    }
    // Header search should navigate to tasks with q
    await page.goto(DASH + '/', { waitUntil: 'networkidle' });
    const searchInput = page.locator('input[type="search"]');
    if (await searchInput.count()) {
      await searchInput.fill('SIN');
      await searchInput.press('Enter');
      await page.waitForTimeout(1000);
      const searchUrl = page.url();
      const searchBody = await page.locator('body').innerText();
      add('A/UIsearch', 'Header search navigates to tasks results', searchUrl.includes('/tasks?q=SIN') || searchBody.includes('SIN') ? 'PASS' : 'FAIL', searchUrl.replace(DASH, ''));
    } else {
      add('A/UIsearch', 'Header search present', 'FAIL', 'search input not found');
    }
    add('console_errors', 'No console errors during admin UI pass', consoleErrors.length === 0 ? 'PASS' : 'FAIL',
      consoleErrors.length === 0 ? 'none' : consoleErrors.slice(0, 3).join(' | '));
  }
} catch (e) {
  add('admin_script', 'Admin Playwright run', 'FAIL', String(e).slice(0, 250));
} finally {
  await browser.close();
}
(await import('node:fs')).writeFileSync(path.join(root, 'docs/reports/evidence/admin_ui_results.json'),
  JSON.stringify({ generated_at: new Date().toISOString(), results }, null, 2));
console.log('SUMMARY:', results.reduce((a, r) => { a[r.status] = (a[r.status] || 0) + 1; return a; }, {}));
