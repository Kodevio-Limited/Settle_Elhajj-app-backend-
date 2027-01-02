'use client';

import React, { useEffect, useState } from 'react';
import { Header } from '@/components/Header';
import { api } from '@/lib/api';

export default function AnalyticsPage() {
  const [data, setData] = useState<any>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    api.getAnalytics().then(setData).catch((e) => setError(e?.message || 'Failed to load analytics'));
  }, []);
  const card = (label: string, value: any, sub?: string) => (
    <div className="bg-white rounded-2xl border border-[#E9E9E9] p-5 shadow-sm">
      <div className="text-xs text-[#5A5F6B]">{label}</div>
      <div className="text-3xl font-semibold text-[#123332] mt-1">{value}</div>
      {sub && <div className="text-xs text-[#8A8F98] mt-1">{sub}</div>}
    </div>
  );
  return (
    <div className="flex-1 flex flex-col min-h-screen">
      <Header title="Analytics" subtitle="Real aggregate numbers only — no personal data" />
      <main className="p-6 md:p-8 space-y-6 max-w-7xl w-full mx-auto">
        {error && <div className="rounded-xl bg-[#FDEBEC] border border-[#F5C2C5] text-[#7A1A1E] text-sm px-4 py-3">{error}</div>}
        {!data ? <div className="text-sm text-[#5A5F6B]">Loading analytics…</div> : (
          <>
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
              {card('App users', data.users?.total ?? 0, `${data.users?.with_household ?? 0} completed onboarding (${data.users?.onboarding_completion_percent ?? 0}%)`)}
              {card('Tasks completed', `${data.tasks?.done ?? 0} / ${data.tasks?.member_tasks_total ?? 0}`, `${data.tasks?.completion_percent ?? 0}% completion`)}
              {card('Households', data.households?.total ?? 0, `${data.content?.published_tasks ?? 0} published tasks`)}
              {card('Reminders', data.reminders?.total ?? 0, `${data.reminders?.sent ?? 0} delivered`)}
            </div>
            <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
              <div className="bg-white rounded-2xl border p-6">
                <h3 className="font-bold text-[#123332] mb-3">Households by move stage</h3>
                {(data.households?.move_stage || []).length === 0 ? <div className="text-xs text-[#8A8F98]">No households yet.</div> :
                  (data.households.move_stage as any[]).map((s) => (
                    <div key={s.move_stage} className="flex justify-between text-sm py-1 border-b last:border-0">
                      <span className="capitalize text-[#2D2F33]">{String(s.move_stage).replace(/_/g, ' ')}</span>
                      <span className="font-semibold">{s.count}</span>
                    </div>
                  ))}
              </div>
              <div className="bg-white rounded-2xl border p-6">
                <h3 className="font-bold text-[#123332] mb-3">Sponsored offer clicks (aggregate)</h3>
                {(data.offer_clicks || []).length === 0 ? <div className="text-xs text-[#8A8F98]">No offer clicks recorded yet.</div> :
                  (data.offer_clicks as any[]).map((o) => (
                    <div key={o.id} className="flex justify-between text-sm py-1 border-b last:border-0">
                      <span className="text-[#2D2F33]">{o.title} <span className="text-xs text-[#8A8F98]">({o.partner})</span></span>
                      <span className="font-semibold">{o.clicks}</span>
                    </div>
                  ))}
              </div>
            </div>
          </>
        )}
      </main>
    </div>
  );
}
