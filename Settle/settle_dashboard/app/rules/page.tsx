'use client';

import React, { useEffect, useMemo, useState } from 'react';
import { Header } from '@/components/Header';
import { api } from '@/lib/api';

export default function RulesPage() {
  const [rules, setRules] = useState<any[]>([]);
  const [selectedId, setSelectedId] = useState('');
  const [ruleJson, setRuleJson] = useState('{}');
  const [appliesTo, setAppliesTo] = useState('');
  const [whyText, setWhyText] = useState('');
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  // test profile
  const [province, setProvince] = useState('ON');
  const [moveStage, setMoveStage] = useState('arrived');
  const [role, setRole] = useState('adult');
  const [flagsJson, setFlagsJson] = useState('{}');
  const [testResult, setTestResult] = useState<any>(null);

  const load = async () => {
    try {
      const res = await api.getRules();
      const list = Array.isArray(res) ? res : [];
      setRules(list);
      if (!selectedId && list.length) selectTask(list[0]);
    } catch (e: any) { setError(e?.message || 'Failed to load rules'); }
  };
  useEffect(() => { load(); }, []);
  const selected = useMemo(() => rules.find((r) => r.id === selectedId), [rules, selectedId]);
  const selectTask = (r: any) => {
    setSelectedId(r.id);
    setRuleJson(JSON.stringify(r.rule || {}, null, 2));
    setAppliesTo(r.applies_to || '');
    setWhyText((r.why || []).join('\n'));
  };
  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedId) return;
    let parsed: any;
    try { parsed = JSON.parse(ruleJson || '{}'); } catch { setError('Rule must be valid JSON'); return; }
    setSaving(true); setError(null); setMessage(null);
    try {
      const why = whyText.split('\n').map((s) => s.trim()).filter(Boolean);
      await api.updateRule(selectedId, { rule: parsed, applies_to: appliesTo, why });
      setMessage('Rule saved.');
      await load();
    } catch (e: any) { setError(e?.message || 'Failed to save rule'); }
    finally { setSaving(false); }
  };
  const runTest = async () => {
    setError(null); setTestResult(null);
    let flags: any = {};
    try { flags = JSON.parse(flagsJson || '{}'); } catch { setError('Flags must be valid JSON'); return; }
    try {
      const res = await api.testRules({ province, move_stage: moveStage, members: [{ role, flags }] });
      setTestResult(res);
    } catch (e: any) { setError(e?.message || 'Test failed'); }
  };
  const stageOptions = ['exploring', 'waiting', 'approved', 'arrived', 'settled'];
  return (
    <div className="flex-1 flex flex-col min-h-screen">
      <Header title="Personalization Rules" subtitle="STARTER · Edit task rules and test the plan against a sample profile" />
      <main className="p-6 md:p-8 space-y-6 max-w-7xl w-full mx-auto">
        {error && <div className="rounded-xl bg-[#FDEBEC] border border-[#F5C2C5] text-[#7A1A1E] text-xs px-4 py-3">{error}</div>}
        {message && <div className="rounded-xl bg-[#E7F3ED] border border-[#B7DCC8] text-[#166534] text-xs px-4 py-3">{message}</div>}
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <div className="bg-white rounded-2xl border p-6 space-y-4">
            <div className="flex items-center justify-between">
              <h3 className="font-bold text-[#123332]">Task rule</h3>
              <button onClick={load} className="text-xs text-[#123332] border rounded-lg px-3 py-1.5 bg-white">Reload</button>
            </div>
            <select value={selectedId} onChange={(e) => { const r = rules.find((x) => x.id === e.target.value); if (r) selectTask(r); }}
              className="w-full px-3 py-2 border rounded-lg text-xs bg-white">
              <option value="">Select task...</option>
              {rules.map((r) => <option key={r.id} value={r.id}>{r.title} ({r.key})</option>)}
            </select>
            {selected && (
              <form onSubmit={save} className="space-y-3 text-xs">
                <div className="text-[11px] text-[#5A5F6B]">Stage: {selected.stage_key} · Requires: {(selected.requires || []).join(', ') || 'none'}</div>
                <div>
                  <label className="block font-semibold mb-1">Applies to</label>
                  <select value={appliesTo} onChange={(e) => setAppliesTo(e.target.value)} className="w-full px-3 py-2 border rounded-lg bg-white">
                    <option value="">Whole household</option><option value="adult">Adults only</option><option value="child">Children</option><option value="student">Students</option>
                  </select>
                </div>
                <div>
                  <label className="block font-semibold mb-1">Rule JSON (empty {'{}'} = everyone)</label>
                  <textarea value={ruleJson} onChange={(e) => setRuleJson(e.target.value)} rows={7} className="w-full px-3 py-2 border rounded-lg font-mono text-xs" />
                </div>
                <div>
                  <label className="block font-semibold mb-1">Why reasons (one per line)</label>
                  <textarea value={whyText} onChange={(e) => setWhyText(e.target.value)} rows={3} className="w-full px-3 py-2 border rounded-lg" />
                </div>
                <button type="submit" disabled={saving} className="px-4 py-2 bg-[#123332] text-white rounded-lg font-semibold">{saving ? 'Saving...' : 'Save rule'}</button>
              </form>
            )}
          </div>
          <div className="bg-white rounded-2xl border p-6 space-y-3">
            <h3 className="font-bold text-[#123332]">Test sample profile</h3>
            <div className="grid grid-cols-3 gap-2 text-xs">
              <div><label className="block font-semibold mb-1">Province</label>
                <select value={province} onChange={(e) => setProvince(e.target.value)} className="w-full px-2 py-2 border rounded-lg bg-white">
                  {['ON','BC','AB','QC','MB','SK','NS','NB'].map((p) => <option key={p}>{p}</option>)}
                </select></div>
              <div><label className="block font-semibold mb-1">Move stage</label>
                <select value={moveStage} onChange={(e) => setMoveStage(e.target.value)} className="w-full px-2 py-2 border rounded-lg bg-white">
                  {stageOptions.map((s) => <option key={s}>{s}</option>)}
                </select></div>
              <div><label className="block font-semibold mb-1">Role</label>
                <select value={role} onChange={(e) => setRole(e.target.value)} className="w-full px-2 py-2 border rounded-lg bg-white">
                  <option value="adult">adult</option><option value="child">child</option><option value="student">student</option>
                </select></div>
            </div>
            <div className="text-xs">
              <label className="block font-semibold mb-1">Member flags JSON (e.g. {'{"needs_school": true}'})</label>
              <textarea value={flagsJson} onChange={(e) => setFlagsJson(e.target.value)} rows={3} className="w-full px-3 py-2 border rounded-lg font-mono" />
            </div>
            <button onClick={runTest} className="px-4 py-2 bg-[#115E59] text-white rounded-lg text-xs font-semibold">Run test</button>
            {testResult && (
              <div className="text-xs space-y-2 max-h-80 overflow-y-auto border-t pt-2">
                <div className="font-semibold">Matches: {testResult.count} tasks for {testResult.province} / {testResult.move_stage}</div>
                {(testResult.tasks || []).map((t: any) => (
                  <div key={t.key} className="p-2 bg-[#F9FAFB] rounded">
                    <div className="font-semibold text-[#123332]">{t.title}</div>
                    <div className="text-[#5A5F6B]">{t.stage_title} · {t.members?.join(', ')}</div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      </main>
    </div>
  );
}
