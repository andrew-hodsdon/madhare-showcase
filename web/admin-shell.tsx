'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import {
  HomeIcon,
  Squares2X2Icon,
  UsersIcon,
  ClipboardDocumentCheckIcon,
  CircleStackIcon,
  AdjustmentsHorizontalIcon,
  DocumentMagnifyingGlassIcon,
  RectangleStackIcon,
} from '@heroicons/react/24/outline';
import { usePrincipal } from '@madhare/web-auth/auth-context';
import { SignOutButton } from '@madhare/web-auth/sign-out-button';
import { signOutAction } from '../../lib/auth-actions';

const NAV: { label: string; href: string; icon: typeof HomeIcon; writeOnly?: boolean }[] = [
  { label: 'Dashboard', href: '/', icon: HomeIcon },
  { label: 'Projects', href: '/projects', icon: RectangleStackIcon },
  { label: 'Sites', href: '/sites', icon: Squares2X2Icon },
  { label: 'Users', href: '/users', icon: UsersIcon, writeOnly: true },
  { label: 'Change log', href: '/change-log', icon: ClipboardDocumentCheckIcon },
  { label: 'Corpus', href: '/corpus', icon: CircleStackIcon },
  { label: 'Retriever', href: '/retriever', icon: AdjustmentsHorizontalIcon },
  { label: 'Logs', href: '/logs', icon: DocumentMagnifyingGlassIcon },
];

export default function AdminShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const principal = usePrincipal();

  // A developer without admin role is read-only — hide write-only affordances.
  const isAdmin = principal.roles.includes('admin');
  const isDeveloperOnly = principal.roles.includes('developer') && !isAdmin;

  const visibleNav = NAV.filter((item) => !(item.writeOnly && isDeveloperOnly));

  return (
    <div className="flex min-h-screen">
      <aside className="w-60 shrink-0 border-r border-[color:var(--border-subtle)] bg-[color:var(--surface-elevated)] px-4 py-6">
        <div className="mb-8 px-3">
          <div className="font-[family-name:var(--font-mono)] text-[10px] font-bold uppercase tracking-[0.25em] text-[color:var(--text-muted)]">
            Mad Hare
          </div>
          <div className="mt-1 text-lg font-semibold text-[color:var(--text-primary)]">Admin</div>
          <div className="mt-1 font-[family-name:var(--font-mono)] text-[10px] text-[color:var(--text-muted)]">
            admin.madhare.ai
          </div>
        </div>
        <nav className="space-y-1" aria-label="Admin">
          {visibleNav.map((item) => {
            const active =
              pathname === item.href || (item.href !== '/' && pathname.startsWith(item.href));
            const Icon = item.icon;
            return (
              <Link
                key={item.href}
                href={item.href}
                className={`flex items-center gap-3 rounded-md px-3 py-2 text-sm transition-colors ${
                  active
                    ? 'bg-[color:var(--primary)]/10 text-[color:var(--primary)]'
                    : 'text-[color:var(--text-secondary)] hover:bg-white/5 hover:text-[color:var(--text-primary)]'
                }`}
              >
                <Icon className="h-4 w-4" aria-hidden />
                <span>{item.label}</span>
              </Link>
            );
          })}
        </nav>
        <div className="mt-10 rounded-md border border-[color:var(--border-subtle)] bg-[color:var(--surface)] p-3 text-xs">
          <div className="font-[family-name:var(--font-mono)] text-[10px] uppercase tracking-wider text-[color:var(--text-muted)]">
            Signed in
          </div>
          <div className="mt-1 text-[color:var(--text-primary)]">{principal.email}</div>
          <div className="font-[family-name:var(--font-mono)] text-[10px] text-[color:var(--text-muted)]">
            {principal.roles.join(', ')}
            {isDeveloperOnly && ' · read-only'}
          </div>
          <SignOutButton
            signOutAction={signOutAction}
            className="mt-2 w-full rounded px-2 py-1 text-left text-xs text-[color:var(--text-muted)] hover:text-[color:var(--text-primary)]"
          />
        </div>
      </aside>
      <main className="flex-1 overflow-y-auto bg-[color:var(--surface)] px-8 py-8">{children}</main>
    </div>
  );
}
