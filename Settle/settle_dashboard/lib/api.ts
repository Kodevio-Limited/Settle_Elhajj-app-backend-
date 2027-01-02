const SERVER_BASE = typeof window === 'undefined'
  ? (process.env.INTERNAL_BACKEND_URL || 'http://127.0.0.1:8001') + '/api/v1'
  : '/api/backend';

export const TOKEN_KEY = 'settle_admin_token';
export const USER_KEY = 'settle_admin_user';

export interface AdminUser {
  id: string;
  email: string;
  username: string;
  first_name?: string;
  last_name?: string;
  admin_role: string;
}

export function getToken(): string | null {
  if (typeof window === 'undefined') return null;
  try {
    return window.localStorage.getItem(TOKEN_KEY);
  } catch {
    return null;
  }
}

export function getStoredUser(): AdminUser | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = window.localStorage.getItem(USER_KEY);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

export function setAuth(token: string, user: AdminUser) {
  if (typeof window === 'undefined') return;
  window.localStorage.setItem(TOKEN_KEY, token);
  window.localStorage.setItem(USER_KEY, JSON.stringify(user));
  // Cookie lets middleware/server components know a session exists.
  document.cookie = `settle_session=1; path=/; SameSite=Lax`;
}

export function clearAuth() {
  if (typeof window === 'undefined') return;
  window.localStorage.removeItem(TOKEN_KEY);
  window.localStorage.removeItem(USER_KEY);
  document.cookie = 'settle_session=; path=/; max-age=0; SameSite=Lax';
}

function buildUrl(path: string) {
  const [pathname, search] = path.split('?');
  const cleanPath = pathname.replace(/\/+$/, '').replace(/^\/+/, '');
  return `${SERVER_BASE}/${cleanPath}${search ? `?${search}` : ''}`;
}

export async function fetchApi<T>(path: string, options?: RequestInit & { skipAuth?: boolean }): Promise<T> {
  const url = buildUrl(path);
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...((options?.headers as Record<string, string>) || {}),
  };
  if (!options?.skipAuth) {
    const token = getToken();
    if (token) headers['Authorization'] = `Token ${token}`;
  }
  try {
    const res = await fetch(url, {
      ...options,
      headers,
      cache: 'no-store',
    });

    if (res.status === 401 && !options?.skipAuth) {
      clearAuth();
      if (typeof window !== 'undefined' && !window.location.pathname.startsWith('/login')) {
        window.location.href = '/login';
      }
      throw new Error('Session expired. Please sign in again.');
    }

    if (!res.ok) {
      let detail = `${res.status} ${res.statusText}`;
      try {
        const body = await res.json();
        detail = body?.detail || body?.error || detail;
      } catch {
        // not JSON
      }
      throw new Error(detail);
    }

    if (res.status === 204) return undefined as T;
    return await res.json();
  } catch (err: any) {
    console.error(`Failed to fetch ${url}:`, err?.message || err);
    throw err;
  }
}

export async function adminLogin(email: string, password: string): Promise<{ token: string; user: AdminUser }> {
  const res = await fetch(buildUrl('/auth/admin-login/'), {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
    body: JSON.stringify({ email, password }),
    cache: 'no-store',
  });
  let body: any = null;
  try {
    body = await res.json();
  } catch {
    body = null;
  }
  if (!res.ok) {
    throw new Error(body?.detail || `${res.status} ${res.statusText}`);
  }
  return body;
}

export async function adminLogout() {
  try {
    if (getToken()) {
      await fetchApi('/auth/logout/', { method: 'POST' });
    }
  } catch {
    // best-effort logout
  } finally {
    clearAuth();
  }
}

export const api = {
  adminLogin,
  adminLogout,
  getMe: () => fetchApi<{ user: AdminUser }>('/me/'),
  getStats: () => fetchApi<{ stats: any; stages: any[]; recent_reports: any[]; recent_audit: any[] }>('/dashboard/stats/'),
  searchDashboard: (q: string) => fetchApi<any>(`/dashboard/search/?q=${encodeURIComponent(q)}`),
  getStages: (stream?: string) => fetchApi<any[]>(`/stages/${stream ? `?stream=${stream}` : ''}`),
  createStage: (data: any) => fetchApi<any>('/stages/', { method: 'POST', body: JSON.stringify(data) }),
  getStageDetail: (key: string) => fetchApi<any>(`/stages/${key}/`),
  updateStage: (key: string, data: any) => fetchApi<any>(`/stages/${key}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deleteStage: (key: string) => fetchApi<any>(`/stages/${key}/`, { method: 'DELETE' }),
  getTasks: (params?: { stage?: string; province?: string; status?: string; q?: string }) => {
    const qp = new URLSearchParams();
    if (params?.stage) qp.set('stage', params.stage);
    if (params?.province) qp.set('province', params.province);
    if (params?.status) qp.set('status', params.status);
    if (params?.q) qp.set('q', params.q);
    const qs = qp.toString();
    return fetchApi<any[]>(`/tasks-manage/${qs ? `?${qs}` : ''}`);
  },
  getTaskDetail: (id: string) => fetchApi<any>(`/tasks-manage/${id}/`),
  updateTask: (id: string, data: any) => fetchApi<any>(`/tasks-manage/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  setTaskStatus: (id: string, status: string) => fetchApi<any>(`/tasks-manage/${id}/status/`, { method: 'POST', body: JSON.stringify({ status }) }),
  createTask: (data: any) => fetchApi<any>('/tasks-manage/', { method: 'POST', body: JSON.stringify(data) }),
  addChecklistItem: (taskId: string, data: any) => fetchApi<any>(`/tasks-manage/${taskId}/checklist/`, { method: 'POST', body: JSON.stringify(data) }),
  updateChecklistItem: (taskId: string, itemId: string, data: any) => fetchApi<any>(`/tasks-manage/${taskId}/checklist/${itemId}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deleteChecklistItem: (taskId: string, itemId: string) => fetchApi<any>(`/tasks-manage/${taskId}/checklist/${itemId}/`, { method: 'DELETE' }),
  addContentBlock: (taskId: string, data: any) => fetchApi<any>(`/tasks-manage/${taskId}/blocks/`, { method: 'POST', body: JSON.stringify(data) }),
  updateContentBlock: (blockId: string, data: any) => fetchApi<any>(`/blocks/${blockId}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deleteContentBlock: (blockId: string) => fetchApi<any>(`/blocks/${blockId}/`, { method: 'DELETE' }),
  getPlaces: (params?: { kind?: string; category?: string }) => {
    const qp = new URLSearchParams();
    if (params?.kind) qp.set('kind', params.kind);
    if (params?.category) qp.set('category', params.category);
    const qs = qp.toString();
    return fetchApi<any[]>(`/places/${qs ? `?${qs}` : ''}`);
  },
  getPlaceCategories: () => fetchApi<any[]>('/place-categories/'),
  createPlace: (data: any) => fetchApi<any>('/places/', { method: 'POST', body: JSON.stringify(data) }),
  updatePlace: (id: string, data: any) => fetchApi<any>(`/places/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deletePlace: (id: string) => fetchApi<any>(`/places/${id}/`, { method: 'DELETE' }),
  getEvents: () => fetchApi<any[]>('/events/'),
  createEvent: (data: any) => fetchApi<any>('/events/', { method: 'POST', body: JSON.stringify(data) }),
  updateEvent: (id: string, data: any) => fetchApi<any>(`/events/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deleteEvent: (id: string) => fetchApi<any>(`/events/${id}/`, { method: 'DELETE' }),
  getPasses: () => fetchApi<any[]>('/passes/'),
  createPass: (data: any) => fetchApi<any>('/passes/', { method: 'POST', body: JSON.stringify(data) }),
  updatePass: (id: string, data: any) => fetchApi<any>(`/passes/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deletePass: (id: string) => fetchApi<any>(`/passes/${id}/`, { method: 'DELETE' }),
  getGuides: () => fetchApi<any[]>('/guides/'),
  createGuide: (data: any) => fetchApi<any>('/guides/', { method: 'POST', body: JSON.stringify(data) }),
  updateGuide: (id: string, data: any) => fetchApi<any>(`/guides/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deleteGuide: (id: string) => fetchApi<any>(`/guides/${id}/`, { method: 'DELETE' }),
  getPathways: () => fetchApi<any[]>('/pathways/'),
  createPathway: (data: any) => fetchApi<any>('/pathways/', { method: 'POST', body: JSON.stringify(data) }),
  updatePathway: (id: string, data: any) => fetchApi<any>(`/pathways/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deletePathway: (id: string) => fetchApi<any>(`/pathways/${id}/`, { method: 'DELETE' }),
  getPartners: () => fetchApi<any[]>('/partners/'),
  createPartner: (data: any) => fetchApi<any>('/partners/', { method: 'POST', body: JSON.stringify(data) }),
  updatePartner: (id: string, data: any) => fetchApi<any>(`/partners/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  getOffers: () => fetchApi<any[]>('/offers/'),
  createOffer: (data: any) => fetchApi<any>('/offers/', { method: 'POST', body: JSON.stringify(data) }),
  updateOffer: (id: string, data: any) => fetchApi<any>(`/offers/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deleteOffer: (id: string) => fetchApi<any>(`/offers/${id}/`, { method: 'DELETE' }),
  getScreens: () => fetchApi<any[]>('/screens/'),
  getUsers: (role?: string) => fetchApi<any[]>(`/users/${role ? `?role=${role}` : ''}`),
  updateUser: (id: string, data: any) => fetchApi<any>(`/users/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  createUser: (data: any) => fetchApi<any>('/users/', { method: 'POST', body: JSON.stringify(data) }),
  getReports: () => fetchApi<any[]>('/ops/reports/'),
  updateReportStatus: (id: string, status: string) => fetchApi<any>(`/ops/reports/${id}/status/`, { method: 'POST', body: JSON.stringify({ status }) }),
  getSources: () => fetchApi<any[]>('/ops/sources/'),
  getAuditLogs: (params?: { action?: string; entity_type?: string; admin?: string; q?: string }) => {
    const qp = new URLSearchParams();
    if (params?.action) qp.set('action', params.action);
    if (params?.entity_type) qp.set('entity_type', params.entity_type);
    if (params?.admin) qp.set('admin', params.admin);
    if (params?.q) qp.set('q', params.q);
    const qs = qp.toString();
    return fetchApi<any[]>(`/ops/audit/${qs ? `?${qs}` : ''}`);
  },
  exportAuditCsv: async (params?: { action?: string; entity_type?: string; admin?: string; q?: string }) => {
    const qp = new URLSearchParams({ export: 'csv' });
    if (params?.action) qp.set('action', params.action);
    if (params?.entity_type) qp.set('entity_type', params.entity_type);
    if (params?.admin) qp.set('admin', params.admin);
    if (params?.q) qp.set('q', params.q);
    const token = typeof window !== 'undefined' ? window.localStorage.getItem(TOKEN_KEY) : null;
    const res = await fetch(`/api/backend/ops/audit?${qp.toString()}`, { headers: token ? { Authorization: `Token ${token}` } : {} });
    if (!res.ok) throw new Error(`Export failed ${res.status}`);
    return res.blob();
  },
  getProvinces: () => fetchApi<any[]>('/provinces/'),
  getUserDetail: (id: string) => fetchApi<any>(`/users/${id}/`),
  getAnalytics: () => fetchApi<any>('/dashboard/analytics/'),
  getTranslations: (params?: { lang?: string; entity_type?: string }) => {
    const qp = new URLSearchParams();
    if (params?.lang) qp.set('lang', params.lang);
    if (params?.entity_type) qp.set('entity_type', params.entity_type);
    const qs = qp.toString();
    return fetchApi<any[]>(`/translations/${qs ? `?${qs}` : ''}`);
  },
  getTranslationEntities: () => fetchApi<any>('/translations/entities/'),
  createTranslation: (data: any) => fetchApi<any>('/translations/', { method: 'POST', body: JSON.stringify(data) }),
  updateTranslation: (id: number, data: any) => fetchApi<any>(`/translations/${id}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  deleteTranslation: (id: number) => fetchApi<any>(`/translations/${id}/`, { method: 'DELETE' }),
  getRules: () => fetchApi<any[]>('/rules/'),
  updateRule: (taskId: string, data: any) => fetchApi<any>(`/rules/${taskId}/`, { method: 'PATCH', body: JSON.stringify(data) }),
  testRules: (data: any) => fetchApi<any>('/rules/test/', { method: 'POST', body: JSON.stringify(data) }),
  getSettings: () => fetchApi<{ settings: Record<string, any> }>('/ops/settings/'),
  saveSettings: (settings: Record<string, any>) => fetchApi<any>('/ops/settings/', { method: 'PATCH', body: JSON.stringify({ settings }) }),
  getNotices: () => fetchApi<any[]>('/ops/notices/'),
  createNotice: (data: any) => fetchApi<any>('/ops/notices/', { method: 'POST', body: JSON.stringify(data) }),
  deleteNotice: (id: string) => fetchApi<any>(`/ops/notices/${id}/`, { method: 'DELETE' }),
  checkSources: () => fetchApi<any>('/ops/sources/check/', { method: 'POST' }),
};
