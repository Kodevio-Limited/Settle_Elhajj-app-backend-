'use client';

import React, { useEffect, useState } from 'react';
import { Header } from '@/components/Header';
import { api } from '@/lib/api';

export default function SettingsPage() {
  const [text, setText] = useState('{}');
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    api.getSettings().then((res) => setText(JSON.stringify(res.settings || {}, null, 2)))
      .catch((e) => setError(e?.message || 'Failed to load settings'))
      .finally(() => setLoading(false));
  }, []);
  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    let parsed: any;
    try { parsed = JSON.parse(text || '{}'); } catch { setError('Settings must be valid JSON'); return; }
    setSaving(true); setError(null); setMessage(null);
    try { await api.saveSettings(parsed); setMessage('Settings saved.'); }
    catch (e: any) { setError(e?.message || 'Failed to save settings'); }
    finally { setSaving(false); }
  };
  return (
    <div className="flex-1 flex flex-col min-h-screen">
      <Header title="App Settings & Feature Flags" subtitle="STARTER · JSON configuration served to the mobile app at /api/v1/public/settings/" />
      <main className="p-6 md:p-8 max-w-4xl w-full mx-auto space-y-4">
        {error && <div className="rounded-xl bg-[#FDEBEC] border border-[#F5C2C5] text-[#7A1A1E] text-xs px-4 py-3">{error}</div>}
        {message && <div className="rounded-xl bg-[#E7F3ED] border border-[#B7DCC8] text-[#166534] text-xs px-4 py-3">{message}</div>}
        <form onSubmit={save} className="bg-white rounded-2xl border p-6 space-y-4">
          {loading ? <div className="text-sm text-[#5A5F6B]">Loading settings…</div> : (
            <>
              <p className="text-xs text-[#5A5F6B]">Example keys: <code className="font-mono">{'{"maintenance_mode": false, "min_supported_version": "1.0.0", "feature_flags": {"explore": true}}'}</code></p>
              <textarea value={text} onChange={(e) => setText(e.target.value)} rows={16} className="w-full px-3 py-2 border rounded-lg font-mono text-xs" />
              <button type="submit" disabled={saving} className="px-4 py-2 bg-[#123332] text-white rounded-lg text-xs font-semibold">{saving ? 'Saving...' : 'Save settings'}</button>
            </>
          )}
        </form>
      </main>
    </div>
  );
}
