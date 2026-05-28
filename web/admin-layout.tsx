import type { Metadata } from 'next';
import './globals.css';
import { requireSession } from '@madhare/web-auth/session';
import { AuthProvider } from '@madhare/web-auth/auth-context';
import AdminShell from './_components/admin-shell';

export const metadata: Metadata = {
  title: 'Mad Hare — Admin',
  description: 'Mad Hare platform host (admin plane).',
};

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  // Requires a valid session — redirects to mh-api login if absent or expired.
  const principal = await requireSession();

  return (
    <html lang="en">
      <body>
        <AuthProvider principal={principal}>
          <AdminShell>{children}</AdminShell>
        </AuthProvider>
      </body>
    </html>
  );
}
