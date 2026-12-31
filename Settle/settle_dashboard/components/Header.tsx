'use client';

import React, { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { Search, Bell } from 'lucide-react';
import { getStoredUser, AdminUser } from '@/lib/api';

interface HeaderProps {
  title?: string;
  subtitle?: string;
}

export const Header: React.FC<HeaderProps> = ({ title, subtitle }) => {
  const router = useRouter();
  const [searchVal, setSearchVal] = useState('');
  const [user, setUser] = useState<AdminUser | null>(null);

  useEffect(() => {
    setUser(getStoredUser());
  }, []);

  const displayName =
    [user?.first_name, user?.last_name].filter(Boolean).join(' ') ||
    user?.email?.split('@')[0] ||
    'Admin';
  const role = user?.admin_role ? user.admin_role.replace(/_/g, ' ') : 'Staff';

  return (
    <header className="h-[90px] bg-white border-b border-[#E9E9E9] px-8 flex items-center justify-between sticky top-0 z-20">
      {title ? (
        <div className="min-w-0 mr-6">
          <h1 className="text-lg font-semibold text-[#123332] font-display truncate">{title}</h1>
          {subtitle && <p className="text-xs text-[#8A8F98] truncate">{subtitle}</p>}
        </div>
      ) : (
        <div />
      )}
      <div className="relative w-80 max-w-[40vw]">
        <Search className="absolute left-4 top-1/2 -translate-y-1/2 text-[#989898]" size={17} />
        <input
          type="search"
          placeholder="Search tasks, places, users..."
          value={searchVal}
          onChange={(e) => setSearchVal(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter' && searchVal.trim()) {
              router.push(`/tasks?q=${encodeURIComponent(searchVal.trim())}`);
            }
          }}
          className="w-full pl-11 pr-5 py-2.5 text-sm bg-[#E9E9E9]/70 text-[#1E1E1E] placeholder-[#989898] rounded-full focus:outline-none focus:bg-white focus:ring-1 focus:ring-[#123332] transition font-sans"
        />
      </div>

      <div className="flex items-center gap-5">
        <button
          onClick={() => router.push('/reports')}
          className="relative w-10 h-10 rounded-full bg-[#F4F4F5] hover:bg-[#E9E9E9] flex items-center justify-center text-[#2D2F33] transition"
          title="Open reports"
        >
          <Bell size={18} />
        </button>

        <div className="flex items-center gap-3 select-none">
          <div className="w-11 h-11 rounded-full bg-[#123332] flex items-center justify-center text-white font-semibold uppercase">
            {displayName.slice(0, 1)}
          </div>
          <div className="flex flex-col">
            <span className="text-[15px] font-medium text-[#123332] leading-tight font-sans capitalize">
              {displayName}
            </span>
            <span className="text-[12px] text-[#989898] leading-tight mt-0.5 font-sans capitalize">
              {role} · {user?.email || ''}
            </span>
          </div>
        </div>
      </div>
    </header>
  );
};
