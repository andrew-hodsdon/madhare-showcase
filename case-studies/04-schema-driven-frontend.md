# Case Study 4 — Schema-driven frontend: one component contract, many sites

## The problem

Mad Hare hosts multiple tenant-facing sites — the Mad Hare marketing site,
the Conflux product site, future client microsites. They share visual DNA
and a fixed component vocabulary, but:

- Each tenant's content is different.
- Some tenants need a single brand-token override (primary color).
- The content team should be able to change a page without a frontend
  developer.
- Agents should be able to assemble a site from a published component list
  without inventing custom CSS.

The naïve approach — each site as a fully hand-rolled Next.js app —
produces the failure mode visible in the prior platform: hardcoded hex
colors scattered across components, divergent styling per site, and a
ratchet of small inconsistencies that compound into "we need to redesign
the whole frontend."

## The shape I designed

A **schema runtime** — a single Next.js component that takes a JSON
description of a page and renders it from a vocabulary of about 30
published components. Every component has:

- A typed `props` contract published in the registry
- A set of named `slots` (typed too)
- An optional `tokens` override (only at the page level, not per-component)

A page schema is then a tree:

```ts
const CONFLUX_SCHEMA: SiteSchema = {
  name: 'Conflux',
  // Conflux uses Mad Hare tokens with an optional primary override at tenant level.
  // tokens: { primary: '#3b6fb3' },
  page: [
    {
      component: 'site-header',
      props: { brand: { label: 'Conflux', href: '/' }, links: [...], cta: {...} },
    },
    {
      component: 'section-container',
      props: { surface: 'page', padding: 'l', maxWidth: 'wide', anchor: 'install' },
      slots: {
        children: [
          {
            component: 'hero-split',
            props: { orientation: 'media-right' },
            slots: {
              copy: [
                { component: 'heading-block', props: { eyebrow: 'Conflux', heading: '...' } },
                { component: 'button',        props: { label: 'Install', href: '#install-steps' } },
              ],
              media: { component: 'node-diagram', props: { hub: { label: 'Conflux' }, spokes: [...] } },
            },
          },
        ],
      },
    },
    // ...
  ],
};

export default function ConfluxHome() {
  return <SchemaRuntime schema={CONFLUX_SCHEMA} />;
}
```

The full Conflux home page schema is in
[`web/conflux-schema-driven-page.tsx`](../web/conflux-schema-driven-page.tsx).

### What this gets

- **Tenants can't drift visually.** The vocabulary is fixed; tokens are
  the only knob. A tenant with two pages and a tenant with two hundred
  use the same components.
- **Content edits don't require a frontend developer.** A schema lives in
  the database (or, transitionally, in a `.tsx` file like the one above);
  editing it is editing a structured doc, not React.
- **Agents can assemble sites.** Given the published component list and
  schema shape, an agent can produce a valid page. Constrained config is
  much easier to generate than freeform JSX.
- **Live components are first-class.** Some components (streaming run
  state, agent inspectors) are inherently dynamic. The schema model
  treats them as published components with a "live" capability — the
  runtime renders the shell from the schema and the component handles
  its own streaming.

## The admin plane

The admin app (`apps/admin/`) is the operator surface — it's where I
manage tenants, projects, users, audit, and the corpus. Unlike the public
sites, it's a conventional Next.js app — routes are typed, components are
hand-rolled, and the session is enforced by a `requireSession()` call in
the root layout.

```tsx
// apps/admin/src/app/layout.tsx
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
```

The shell renders a sidebar nav filtered by role — a `developer` without
`admin` role sees a read-only navigation; the write surfaces are hidden:

```tsx
const isAdmin = principal.roles.includes('admin');
const isDeveloperOnly = principal.roles.includes('developer') && !isAdmin;
const visibleNav = NAV.filter((item) => !(item.writeOnly && isDeveloperOnly));
```

Server components do the data fetching. The `getAdminDashboard()` helper
in [`web/admin-project-api.ts`](../web/admin-project-api.ts) calls the
mh-api `/v1/admin/projects` endpoint with the user's session cookie
auto-forwarded — no client-side fetch, no `useEffect` for the initial
load:

```tsx
export default async function ProjectsDashboardPage() {
  const dashboard = await getAdminDashboard();
  // group by tenant, render server-side
}
```

Mutations are the inverse: client components call route handlers that
proxy to mh-api, so server-only auth tokens never enter the browser.

## What this got us

- A frontend that scales to N tenant sites without N tenant
  refactor-sprints.
- An admin plane that doesn't need its own auth — it borrows mh-api's
  Google OAuth flow.
- A constrained surface that agents and content editors can both author
  against.

## What to read next

- [`web/conflux-schema-driven-page.tsx`](../web/conflux-schema-driven-page.tsx) — the schema runtime entrypoint
- [`web/admin-shell.tsx`](../web/admin-shell.tsx) — the admin sidebar + role-based nav
- [`web/admin-projects-page.tsx`](../web/admin-projects-page.tsx) — server-component data fetching
- [`web/admin-project-api.ts`](../web/admin-project-api.ts) — typed fetch wrapper
