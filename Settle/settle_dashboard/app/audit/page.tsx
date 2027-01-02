'use client';

import React, { useEffect, useState } from 'react';
import { Header } from '@/components/Header';
import { api } from '@/lib/api';
import { AuditLogItem } from '@/lib/types';
import { Download, RefreshCw } from 'lucide-react';

export default function AuditPage() {
  const [logs, setLogs] = useState<AuditLogItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [action, setAction] = useState('');
  const [entityType, setEntityType] = useState('');
  const [q, setQ] = useState('');

  const load = async () => {
    try {
      setLoading(true);
      const res = await api.getAuditLogs({ action: action || undefined, entity_type: entityType || undefined, q: q || undefined });
      setLogs(Array.isArray(res) ? res : []);
    } catch (e) {
      console.error(e);
    } finally { setLoading(false); }
  };
  useEffect(() => { load(); }, [action, entityType]);

  const download = async () => {
    try {
      const blob = await api.exportAuditCsv({ action: action || undefined, entity_type: entityType || undefined, q: q || undefined });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url; a.download = 'settle-audit-log.csv'; a.click();
      URL.revokeObjectURL(url);
    } catch (e: any) { alert(e?.message || 'Export failed'); }
  };

  return (
    <div className="flex-1 flex flex-col min-h-screen">
      <Header title="Admin Audit History" subtitle="Full immutable audit trail of content additions, edits, publishes, and soft-deletions" />
      <main className="p-6 md:p-8 space-y-6 flex-1 max-w-7xl w-full mx-auto">
        <div className="flex flex-wrap items-center gap-3 bg-white rounded-2xl border p-4">
          <select value={action} onChange={(e) => setAction(e.target.value)} className="px-3 py-2 border rounded-lg text-xs bg-white">
            <option value="">All actions</option>
            {['create','update','publish','status','archive','delete','rule_update','deactivate'].map((a) => <option key={a} value={a}>{a}</option>)}
          </select>
          <input value={entityType} onChange={(e) => setEntityType(e.target.value)} placeholder="Entity type (e.g. task)"
            className="px-3 py-2 border rounded-lg text-xs w-44" />
          <form onSubmit={(e) => { e.preventDefault(); load(); }} className="flex gap-2">
            <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search admin/action/entity"
              className="px-3 py-2 border rounded-lg text-xs w-52" />
            <button type="submit" className="px-3 py-2 bg-[#123332] text-white rounded-lg text-xs font-semibold">Search</button>
          </form>
          <button onClick={load} className="p-2 border rounded-lg bg-white" title="Refresh"><RefreshCw size={14} className={loading ? 'animate-spin' : ''} /></button>
          <button onClick={download} className="ml-auto flex items-center gap-2 px-4 py-2 bg-[#115E59] text-white rounded-lg text-xs font-semibold">
            <Download size={14} /> Export CSV
          </button>
        </div>
        <div className="bg-white rounded-2xl border border-[#DEDEE2] shadow-sm overflow-hidden">
          <table className="w-full text-left text-sm">
            <thead className="bg-[#F9FAFB] text-xs font-semibold text-[#5A5F6B] border-b uppercase">
              <tr>
                <th className="px-6 py-3.5">Admin Staff</th>
                <th className="px-6 py-3.5">Action</th>
                <th className="px-6 py-3.5">Entity Type</th>
                <th className="px-6 py-3.5">Timestamp</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#F0F0F0]">
              {logs.length === 0 ? (
                <tr><td colSpan={4} className="px-6 py-12 text-center text-xs text-[#5A5F6B]">
                  No audit records match the current filter.
                </td></tr>
              ) : logs.map((l) => (
                <tr key={l.id} className="hover:bg-[#F9FAFB] transition text-xs">
                  <td className="px-6 py-4 font-semibold text-[#123332]">{l.admin}</td>
                  <td className="px-6 py-4 font-mono font-bold uppercase text-[#115E59]">{l.action}</td>
                  <td className="px-6 py-4 capitalize text-[#5A5F6B]">{l.entity_type}</td>
                  <td className="px-6 py-4 text-[#5A5F6B]">{l.created_at}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </main>
    </div>
  );
}
