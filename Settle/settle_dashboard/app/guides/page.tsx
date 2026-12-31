'use client';

import React, { useEffect, useState } from 'react';
import { Header } from '@/components/Header';
import { StatusBadge } from '@/components/StatusBadge';
import { api } from '@/lib/api';
import { Plus, Trash2, X } from 'lucide-react';

type Tab = 'events' | 'passes' | 'guides';

export default function GuidesContentPage() {
  const [tab, setTab] = useState<Tab>('events');
  const [events, setEvents] = useState<any[]>([]);
  const [passes, setPasses] = useState<any[]>([]);
  const [guides, setGuides] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [showModal, setShowModal] = useState(false);
  const [title, setTitle] = useState('');
  const [key, setKey] = useState('');
  const [whenText, setWhenText] = useState('');
  const [status, setStatus] = useState('published');
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    try {
      setLoading(true);
      setError(null);
      const [e, p, g] = await Promise.all([api.getEvents(), api.getPasses(), api.getGuides()]);
      setEvents(e);
      setPasses(p);
      setGuides(g);
    } catch (err: any) {
      setError(err?.message || 'Failed to load content');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  const rows = tab === 'events' ? events : tab === 'passes' ? passes : guides;

  const create = async (e: React.FormEvent) => {
    e.preventDefault();
    setSaving(true);
    setError(null);
    try {
      if (tab === 'events') {
        await api.createEvent({ key: key || undefined, title, when_text: whenText, status });
      } else if (tab === 'passes') {
        await api.createPass({ key: key || undefined, title, status });
      } else {
        await api.createGuide({ key: key || undefined, title, status });
      }
      setShowModal(false);
      setTitle('');
      setKey('');
      setWhenText('');
      setStatus('published');
      await load();
    } catch (err: any) {
      setError(err?.message || 'Failed to create');
    } finally {
      setSaving(false);
    }
  };

  const toggleStatus = async (row: any) => {
    const next = row.status === 'published' ? 'draft' : 'published';
    try {
      if (tab === 'events') await api.updateEvent(row.id, { status: next });
      else if (tab === 'passes') await api.updatePass(row.id, { status: next });
      else await api.updateGuide(row.id, { status: next });
      await load();
    } catch (err: any) {
      alert(err?.message || 'Failed to update');
    }
  };

  const remove = async (row: any) => {
    if (!confirm(`Archive "${row.title}"?`)) return;
    try {
      if (tab === 'events') await api.deleteEvent(row.id);
      else if (tab === 'passes') await api.deletePass(row.id);
      else await api.deleteGuide(row.id);
      await load();
    } catch (err: any) {
      alert(err?.message || 'Failed to archive');
    }
  };

  return (
    <div className="flex-1 flex flex-col min-h-screen">
      <Header title="Guides, Events &amp; Free Passes" subtitle="Publish Explore events, free passes and help guides shown in the mobile app" />

      <main className="p-6 md:p-8 space-y-6 flex-1 max-w-7xl w-full mx-auto">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex gap-2">
            {(['events', 'passes', 'guides'] as Tab[]).map((t) => (
              <button
                key={t}
                onClick={() => setTab(t)}
                className={`px-4 py-2 rounded-full text-xs font-semibold capitalize transition ${
                  tab === t ? 'bg-[#123332] text-white' : 'bg-white border border-[#DEDEE2] text-[#123332]'
                }`}
              >
                {t} ({t === 'events' ? events.length : t === 'passes' ? passes.length : guides.length})
              </button>
            ))}
          </div>
          <button
            onClick={() => setShowModal(true)}
            className="flex items-center gap-2 px-4 py-2 bg-[#123332] hover:bg-[#1B4745] text-white rounded-lg text-xs font-semibold shadow-sm transition"
          >
            <Plus size={15} />
            <span>Add {tab.slice(0, -1)}</span>
          </button>
        </div>

        {error && (
          <div className="rounded-xl bg-[#FDEBEC] border border-[#F5C2C5] text-[#7A1A1E] text-xs px-4 py-3">{error}</div>
        )}

        <div className="bg-white rounded-2xl border border-[#DEDEE2] shadow-sm overflow-hidden">
          <table className="w-full text-left text-sm">
            <thead className="bg-[#F9FAFB] text-xs font-semibold text-[#5A5F6B] border-b uppercase">
              <tr>
                <th className="px-6 py-3.5">Title &amp; Key</th>
                {tab === 'events' && <th className="px-6 py-3.5">When</th>}
                <th className="px-6 py-3.5">Status</th>
                <th className="px-6 py-3.5 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#F0F0F0]">
              {loading ? (
                <tr><td colSpan={4} className="px-6 py-10 text-center text-[#5A5F6B]">Loading...</td></tr>
              ) : rows.length === 0 ? (
                <tr><td colSpan={4} className="px-6 py-10 text-center text-[#5A5F6B]">Nothing here yet.</td></tr>
              ) : rows.map((row) => (
                <tr key={row.id} className="hover:bg-[#F9FAFB]">
                  <td className="px-6 py-4">
                    <div className="font-semibold text-[#123332]">{row.title}</div>
                    <div className="text-xs text-[#5A5F6B] font-mono">{row.key}</div>
                  </td>
                  {tab === 'events' && <td className="px-6 py-4 text-xs text-[#5A5F6B]">{row.when_text || '—'}</td>}
                  <td className="px-6 py-4"><StatusBadge status={row.status} size="sm" /></td>
                  <td className="px-6 py-4 text-right space-x-2">
                    <button
                      onClick={() => toggleStatus(row)}
                      className="px-3 py-1.5 border border-[#DEDEE2] rounded-lg text-xs font-semibold text-[#123332] hover:bg-[#F4F4F5]"
                    >
                      {row.status === 'published' ? 'Unpublish' : 'Publish'}
                    </button>
                    <button
                      onClick={() => remove(row)}
                      className="p-1.5 text-[#A82227] hover:bg-[#FDEBEC] rounded-md inline-flex"
                      title="Archive"
                    >
                      <Trash2 size={15} />
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        {showModal && (
          <div className="fixed inset-0 z-50 bg-black/40 backdrop-blur-sm flex items-center justify-center p-4">
            <div className="bg-white rounded-2xl max-w-md w-full p-6 shadow-2xl space-y-4">
              <div className="flex items-center justify-between border-b pb-3">
                <h3 className="font-bold text-[#123332] font-display capitalize">Add {tab.slice(0, -1)}</h3>
                <button onClick={() => setShowModal(false)} className="text-gray-400"><X size={18} /></button>
              </div>
              <form onSubmit={create} className="space-y-3 text-xs">
                <div>
                  <label className="block font-semibold mb-1 text-[#123332]">Title</label>
                  <input required value={title} onChange={(e) => setTitle(e.target.value)}
                    className="w-full px-3 py-2 border rounded-lg focus:outline-none focus:ring-1 focus:ring-[#123332]" />
                </div>
                <div>
                  <label className="block font-semibold mb-1 text-[#123332]">Key (optional slug)</label>
                  <input value={key} onChange={(e) => setKey(e.target.value)} placeholder="e.g. winter-walk"
                    className="w-full px-3 py-2 border rounded-lg focus:outline-none focus:ring-1 focus:ring-[#123332]" />
                </div>
                {tab === 'events' && (
                  <div>
                    <label className="block font-semibold mb-1 text-[#123332]">When</label>
                    <input value={whenText} onChange={(e) => setWhenText(e.target.value)} placeholder="Saturday 10 am"
                      className="w-full px-3 py-2 border rounded-lg focus:outline-none focus:ring-1 focus:ring-[#123332]" />
                  </div>
                )}
                <div>
                  <label className="block font-semibold mb-1 text-[#123332]">Status</label>
                  <select value={status} onChange={(e) => setStatus(e.target.value)}
                    className="w-full px-3 py-2 border rounded-lg bg-white">
                    <option value="published">Published</option>
                    <option value="draft">Draft</option>
                    <option value="in_review">In review</option>
                    <option value="archived">Archived</option>
                  </select>
                </div>
                <div className="pt-3 flex justify-end gap-2 border-t">
                  <button type="button" onClick={() => setShowModal(false)} className="px-3 py-1.5 border rounded-lg">Cancel</button>
                  <button type="submit" disabled={saving}
                    className="px-4 py-1.5 bg-[#123332] text-white rounded-lg font-medium hover:bg-[#1B4745]">
                    {saving ? 'Saving...' : 'Create'}
                  </button>
                </div>
              </form>
            </div>
          </div>
        )}
      </main>
    </div>
  );
}
