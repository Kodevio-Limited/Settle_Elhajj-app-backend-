'use client';

import React, { useState } from 'react';
import { useRouter } from 'next/navigation';
import Image from 'next/image';
import { adminLogin, setAuth } from '@/lib/api';

export default function LoginPage() {
  const router = useRouter();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError(null);
    try {
      const res = await adminLogin(email.trim(), password);
      setAuth(res.token, res.user);
      router.replace('/');
    } catch (err: any) {
      setError(err?.message || 'Sign in failed');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="flex-1 h-full overflow-y-auto flex items-center justify-center bg-[#F4F4F5] p-6">
      <div className="w-full max-w-md bg-white rounded-2xl border border-[#E9E9E9] shadow-sm p-8 space-y-6">
        <div className="flex flex-col items-center gap-3 text-center">
          <Image src="/logo.png" alt="Settle" width={150} height={46} className="object-contain" priority />
          <div>
            <h1 className="text-2xl font-semibold text-[#123332] font-display">Admin sign in</h1>
            <p className="text-xs text-[#5A5F6B] mt-1">Content &amp; operations dashboard for Settle Canada</p>
          </div>
        </div>

        {error && (
          <div className="rounded-xl bg-[#FDEBEC] border border-[#F5C2C5] text-[#7A1A1E] text-xs px-4 py-3">
            {error}
          </div>
        )}

        <form onSubmit={submit} className="space-y-4">
          <div>
            <label className="block text-xs font-semibold text-[#123332] mb-1.5">Email</label>
            <input
              type="email"
              required
              autoComplete="username"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="admin@settle.ca"
              className="w-full px-4 py-2.5 text-sm border border-[#DEDEE2] rounded-xl focus:outline-none focus:ring-1 focus:ring-[#123332]"
            />
          </div>
          <div>
            <label className="block text-xs font-semibold text-[#123332] mb-1.5">Password</label>
            <input
              type="password"
              required
              autoComplete="current-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="••••••••••"
              className="w-full px-4 py-2.5 text-sm border border-[#DEDEE2] rounded-xl focus:outline-none focus:ring-1 focus:ring-[#123332]"
            />
          </div>
          <button
            type="submit"
            disabled={loading}
            className="w-full py-2.5 rounded-xl bg-[#123332] text-white text-sm font-semibold hover:bg-[#1B4745] transition disabled:opacity-60"
          >
            {loading ? 'Signing in…' : 'Sign in'}
          </button>
        </form>

        <p className="text-[11px] leading-relaxed text-[#8A8F98] text-center">
          Default seeded account: <span className="font-mono">admin@settle.ca</span> /{' '}
          <span className="font-mono">SettleAdmin2026!</span>
          <br />Change these with DJANGO_SUPERUSER_EMAIL / DJANGO_SUPERUSER_PASSWORD before going live.
        </p>
      </div>
    </div>
  );
}
