'use client';

import React, { useEffect, useState } from 'react';
import { Header } from '@/components/Header';
import { api } from '@/lib/api';
import { Trash2, Plus, RefreshCw } from 'lucide-react';

export default function TranslationsPage() {
  const [translations, setTranslations] = useState<any[]>([]);
  const [entities, setEntities] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [entityId, setEntityId] = useState('');
  const [field, setField] = useState('title');
  const [lang, setLang] = useState('fr');
  const [value, setValue] = useState('');
  const [saving, setSaving] = useState(false);
  const [filterLang, setFilterLang] = useState('');

  const load = async () => {
    try {
      setLoading(true);
      const [tr, en] = await Promise.all([api.getTranslations(filterLang ? { lang: filterLang } : undefined), api.getTranslationEntities()]);
      setTranslations(Array.isArray(tr) ? tr : []);
      setEntities(Array.isArray(en?.items) ? en.items : []);
      if (!entityId && en?.items?.length) setEntityId(en.items[0].entity_id);
    } catch (e: any) {
      setError(e?.message || 'Failed to load translations');
    } finally { setLoading(false); }
  };
  useEffect(() => { load(); }, [filterLang]);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    const entity = entities.find((x) => x.entity_id === entityId);
    if (!entity || !value.trim()) return;
    setSaving(true); setError(null);
    try {
      await api.createTranslation({ entity_type: entity.entity_type, entity_id: entityId, field, lang, value: value.trim() });
      setValue('');
      await load();
    } catch (e: any) { setError(e?.message || 'Failed to save translation'); }
    finally { setSaving(false); }
  };
  const remove = async (id: number) => {
    if (!confirm('Delete this translation?')) return;
    try { await api.deleteTranslation(id); await load(); } catch (e: any) { alert(e?.message || 'Delete failed'); }
  };

  return (
    <div className="flex-1 flex flex-col min-h-screen">
      <Header title="Translations (EN / FR / AR)" subtitle="Manage translated content fields; English is the fallback" />
      <main className="p-6 md:p-8 space-y-6 max-w-7xl w-full mx-auto">
        {error && <div className="rounded-xl bg-[#FDEBEC] border border-[#F5C2C5] text-[#7A1A1E] text-xs px-4 py-3">{error}</div>}
        <form onSubmit={save} className="bg-white rounded-2xl border p-6 space-y-4">
          <h3 className="font-bold text-[#123332]">Add / update translation</h3>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-3 text-xs">
            <div className="md:col-span-2">
              <label className="block font-semibold mb-1">Content item</label>
              <select value={entityId} onChange={(e) => setEntityId(e.target.value)} className="w-full px-3 py-2 border rounded-lg bg-white">
                {entities.map((en) => <option key={`${en.entity_type}-${en.entity_id}`} value={en.entity_id}>{en.label}</option>)}
              </select>
            </div>
            <div>
              <label className="block font-semibold mb-1">Field</label>
              <select value={field} onChange={(e) => setField(e.target.value)} className="w-full px-3 py-2 border rounded-lg bg-white">
                <option value="title">title</option><option value="summary">summary</option><option value="description">description</option>
              </select>
            </div>
            <div>
              <label className="block font-semibold mb-1">Language</label>
              <select value={lang} onChange={(e) => setLang(e.target.value)} className="w-full px-3 py-2 border rounded-lg bg-white">
                <option value="fr">French (fr)</option><option value="ar">Arabic (ar)</option><option value="en">English (en)</option>
              </select>
            </div>
            <div className="md:col-span-2">
              <label className="block font-semibold mb-1">Translated text</label>
              <textarea value={value} onChange={(e) => setValue(e.target.value)} rows={2} required
                className="w-full px-3 py-2 border rounded-lg" placeholder="Enter translation..." />
            </div>
          </div>
          <button type="submit" disabled={saving} className="flex items-center gap-2 px-4 py-2 bg-[#123332] text-white text-xs font-semibold rounded-lg">
            <Plus size={14} /> {saving ? 'Saving...' : 'Save translation'}
          </button>
        </form>
        <div className="flex items-center gap-3">
          <select value={filterLang} onChange={(e) => setFilterLang(e.target.value)} className="px-3 py-2 border rounded-lg text-xs bg-white">
            <option value="">All languages</option><option value="fr">French</option><option value="ar">Arabic</option><option value="en">English</option>
          </select>
          <button onClick={load} className="p-2 border rounded-lg bg-white" title="Refresh"><RefreshCw size={14} /></button>
        </div>
        <div className="bg-white rounded-2xl border overflow-hidden">
          <table className="w-full text-left text-sm">
            <thead className="bg-[#F9FAFB] text-xs text-[#5A5F6B] uppercase">
              <tr><th className="px-4 py-3">Entity</th><th className="px-4 py-3">Field</th><th className="px-4 py-3">Lang</th><th className="px-4 py-3">Value</th><th className="px-4 py-3 text-right">Actions</th></tr>
            </thead>
            <tbody className="divide-y">
              {loading ? <tr><td colSpan={5} className="px-4 py-8 text-center text-xs">Loading...</td></tr> :
                translations.length === 0 ? <tr><td colSpan={5} className="px-4 py-8 text-center text-xs text-[#8A8F98]">No translations yet.</td></tr> :
                translations.map((t) => {
                  const ent = entities.find((x) => x.entity_id === t.entity_id);
                  return (
                    <tr key={t.id} className="text-xs">
                      <td className="px-4 py-3"><div className="font-semibold">{ent?.label || t.entity_id}</div><div className="text-[#8A8F98]">{t.entity_type}</div></td>
                      <td className="px-4 py-3">{t.field}</td><td className="px-4 py-3 uppercase">{t.lang}</td>
                      <td className="px-4 py-3">{t.value}</td>
                      <td className="px-4 py-3 text-right"><button onClick={() => remove(t.id)} className="p-1.5 text-[#A82227]"><Trash2 size={14} /></button></td>
                    </tr>
                  );
                })}
            </tbody>
          </table>
        </div>
      </main>
    </div>
  );
}
