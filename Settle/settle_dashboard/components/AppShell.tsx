'use client';

import React, { useEffect, useState } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import { Sidebar } from '@/components/Sidebar';
import { clearAuth, getToken, api } from '@/lib/api';

export function AppShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const isLogin = pathname === '/login';
  const [ready, setReady] = useState(false);

  useEffect(() => {
    let active = true;
    if (isLogin) {
      setReady(true);
      return;
    }
    if (!getToken()) {
      router.replace('/login');
      return;
    }
    api.getMe()
      .then(() => {
        if (active) setReady(true);
      })
      .catch(() => {
        clearAuth();
        if (active) router.replace('/login');
      });
    return () => {
      active = false;
    };
  }, [isLogin, pathname, router]);

  if (isLogin) return <>{children}</>;
  if (!ready) {
    return (
      <div className="flex-1 flex items-center justify-center h-full text-sm text-[#5A5F6B]">
        Checking your session…
      </div>
    );
  }
  return (
    <>
      <Sidebar />
      <div className="flex-1 flex flex-col min-w-0 h-full overflow-y-auto bg-[#F4F4F5]">
        {children}
      </div>
    </>
  );
}
