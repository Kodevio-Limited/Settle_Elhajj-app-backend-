import type { Metadata } from 'next';
import './globals.css';
import { AppShell } from '@/components/AppShell';

export const metadata: Metadata = {
  title: 'Settle Canada - Admin Dashboard',
  description: 'Template-driven content & operations management for Settle Canada',
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="en" className="h-full">
      <body className="bg-[#F4F4F5] text-[#123332] h-full flex overflow-hidden antialiased font-sans">
        <AppShell>{children}</AppShell>
      </body>
    </html>
  );
}
