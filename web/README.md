# Web — Next.js admin + schema-driven sites

Mad Hare ships two flavors of Next.js application:

- **The admin plane** — a conventional Next.js app (server components,
  hand-rolled UI, role-based nav) that operators use to steward every
  tenant.
- **Public/tenant sites** — apps where the home page is a **schema
  document** rendered by a shared component runtime. Multiple tenant
  sites share one component vocabulary.

## What's here

| File | What it shows |
|---|---|
| [`admin-layout.tsx`](./admin-layout.tsx) | Root layout — server-side session gate via `requireSession()`. Redirect to mh-api login on absent/expired session. |
| [`admin-shell.tsx`](./admin-shell.tsx) | Sidebar nav with role-based filtering. A `developer` without `admin` sees a read-only nav. |
| [`admin-projects-page.tsx`](./admin-projects-page.tsx) | Server component that fetches `/v1/admin/projects` and groups projects by tenant. Demonstrates the data-fetch shape used across the app. |
| [`admin-project-api.ts`](./admin-project-api.ts) | Thin typed fetch wrapper that auto-forwards the session cookie to mh-api. |
| [`conflux-schema-driven-page.tsx`](./conflux-schema-driven-page.tsx) | The Conflux home page as a JSON tree fed to `<SchemaRuntime>`. One vocabulary of ~30 components renders the page. |

## Patterns worth pointing at

### Server-side session gate

The admin app's root layout is `async` and calls `requireSession()`
**before** rendering. If the session is absent or expired, the function
throws a `redirect()` that Next.js handles automatically.

```tsx
export default async function RootLayout({ children }: { children: React.ReactNode }) {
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
```

The middleware (`apps/admin/src/middleware.ts` in the platform) provides
an additional fast-path that redirects unauthenticated requests before
they hit the layout — but the layout's `requireSession()` is the
authoritative check.

### Server components do the initial fetch

Every page in the admin app does its initial data fetch in a server
component:

```tsx
export default async function ProjectsDashboardPage() {
  const dashboard = await getAdminDashboard();
  // group by tenant, render server-side
}
```

This means:

- No client-side `useEffect` for the initial load.
- The session cookie is auto-forwarded by Next's fetch — no manual
  header threading.
- The HTML the browser receives already has the data rendered. No
  loading spinner on a fresh navigation.

Mutations are the inverse. Client components call route handlers under
`/api/v1/projects/*` that proxy to mh-api. Server-only auth tokens never
enter the browser.

### Role-based nav filtering

The shell reads the principal from context (the `AuthProvider` from the
layout) and filters the nav:

```tsx
const isAdmin = principal.roles.includes('admin');
const isDeveloperOnly = principal.roles.includes('developer') && !isAdmin;
const visibleNav = NAV.filter((item) => !(item.writeOnly && isDeveloperOnly));
```

This is **affordance hiding**, not access control. Access control lives
in `mh-api`'s permissions guard. The shell's filter just keeps the UI
from displaying surfaces the user can't successfully use.

### Schema-driven pages

The Conflux home page is *not* hand-rolled JSX. It's a `SiteSchema`
object — a tree of component invocations with typed props and slots —
fed to `<SchemaRuntime>`:

```tsx
const CONFLUX_SCHEMA: SiteSchema = {
  name: 'Conflux',
  page: [
    { component: 'site-header', props: { ... } },
    { component: 'section-container', props: { ... }, slots: { children: [...] } },
    // ...
  ],
};

export default function ConfluxHome() {
  return <SchemaRuntime schema={CONFLUX_SCHEMA} />;
}
```

The component vocabulary (~30 components: `site-header`,
`section-container`, `hero-split`, `heading-block`, `card-grid`, `card`,
`button`, `node-diagram`, `prose-block`, `site-footer`, ...) is published
once. Each component has a typed `props` contract and named, typed
`slots`. A tenant site is a schema document, not a custom React app.

See [case study 4](../case-studies/04-schema-driven-frontend.md) for why.

## What's deliberately not here

- The component library itself (`packages/library-v2/`). It's the part
  that's most in-flux — what's interesting is the **shape of the
  contract** (this schema), not the implementations.
- The route handlers under `/api/v1/projects/*` — they're thin
  fetch-and-forward proxies. The pattern is fully visible in
  `admin-project-api.ts`.
- Any tenant-specific schemas other than Conflux's home page.
