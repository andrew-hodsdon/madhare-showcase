import Link from 'next/link';
import { getAdminDashboard } from '@/lib/project-api';
import { HealthBadge } from './_components/health-badge';

export const dynamic = 'force-dynamic';

export default async function ProjectsDashboardPage() {
  let dashboard;
  try {
    dashboard = await getAdminDashboard();
  } catch (err) {
    return (
      <section className="max-w-4xl">
        <div className="font-[family-name:var(--font-mono)] text-[11px] uppercase tracking-[0.25em] text-[color:var(--text-muted)]">
          Admin · Projects
        </div>
        <h1 className="mt-2 text-3xl font-semibold text-[color:var(--text-primary)]">Projects</h1>
        <div className="mt-8 rounded-lg border border-dashed border-[color:var(--border-subtle)] bg-[color:var(--surface-elevated)] p-8 text-sm text-[color:var(--text-muted)]">
          Could not reach mh-api:{' '}
          <code className="font-[family-name:var(--font-mono)] text-[color:var(--error)]">
            {err instanceof Error ? err.message : String(err)}
          </code>
          <div className="mt-2 text-[11px]">Start mh-api on port 3001 and reload.</div>
        </div>
      </section>
    );
  }

  // Group projects by tenant, preserving the server-side ordering
  // (madhare platform/internal first, then client tenants alphabetically).
  const tenantGroups = new Map<
    string,
    { displayName: string; slug: string; entries: typeof dashboard.projects }
  >();
  for (const entry of dashboard.projects) {
    const { tenant_id, tenant_display_name, tenant_slug } = entry.tenant;
    const group = tenantGroups.get(tenant_id) ?? {
      displayName: tenant_display_name,
      slug: tenant_slug,
      entries: [],
    };
    group.entries.push(entry);
    tenantGroups.set(tenant_id, group);
  }

  const totalCount = dashboard.projects.length;

  return (
    <section className="max-w-4xl">
      <div className="font-[family-name:var(--font-mono)] text-[11px] uppercase tracking-[0.25em] text-[color:var(--text-muted)]">
        Admin · Projects
      </div>
      <h1 className="mt-2 text-3xl font-semibold text-[color:var(--text-primary)]">Projects</h1>
      <p className="mt-3 max-w-2xl text-sm text-[color:var(--text-secondary)]">
        {totalCount} project{totalCount !== 1 ? 's' : ''} across {tenantGroups.size} tenant
        {tenantGroups.size !== 1 ? 's' : ''} — health, active plans, and latest status.
      </p>

      <div className="mt-8 space-y-10">
        {Array.from(tenantGroups.entries()).map(([tenantId, group]) => (
          <div key={tenantId}>
            {/* Tenant section header */}
            <div className="mb-4 flex items-center gap-3">
              <span className="font-[family-name:var(--font-mono)] text-[11px] uppercase tracking-[0.2em] text-[color:var(--text-muted)]">
                {group.displayName}
              </span>
              <span className="font-[family-name:var(--font-mono)] text-[10px] text-[color:var(--text-muted)]">
                · {group.slug}
              </span>
              <span className="ml-auto font-[family-name:var(--font-mono)] text-[10px] text-[color:var(--text-muted)]">
                {group.entries.length} project{group.entries.length !== 1 ? 's' : ''}
              </span>
            </div>

            <ul className="space-y-4">
              {group.entries.map(({ project, active_plans, latest_status, open_item_count }) => (
                <li
                  key={project.id}
                  className="rounded-lg border border-[color:var(--border-subtle)] bg-[color:var(--surface-elevated)]"
                >
                  <Link
                    href={`/projects/${project.id}`}
                    className="block px-5 py-5 transition-colors hover:bg-white/5"
                  >
                    {/* Header row */}
                    <div className="flex flex-wrap items-center gap-3">
                      <span className="text-lg font-semibold text-[color:var(--text-primary)]">
                        {project.display_name}
                      </span>
                      <HealthBadge health={project.health} />
                      <span className="ml-auto font-[family-name:var(--font-mono)] text-[11px] text-[color:var(--text-muted)]">
                        {open_item_count} open item{open_item_count !== 1 ? 's' : ''}
                      </span>
                    </div>

                    {/* Description */}
                    {project.description ? (
                      <p className="mt-1 text-sm text-[color:var(--text-secondary)]">
                        {project.description}
                      </p>
                    ) : null}

                    {/* Active plans */}
                    {active_plans.length > 0 ? (
                      <div className="mt-3 flex flex-wrap gap-2">
                        {active_plans.map((plan) => (
                          <span
                            key={plan.plan_key}
                            className="inline-flex items-center gap-1.5 rounded-full border border-[color:var(--border-subtle)] bg-[color:var(--surface)] px-3 py-1 font-[family-name:var(--font-mono)] text-[11px] text-[color:var(--text-secondary)]"
                          >
                            <span
                              className={`h-1.5 w-1.5 shrink-0 rounded-full ${
                                plan.health === 'green'
                                  ? 'bg-[color:var(--success)]'
                                  : plan.health === 'yellow'
                                    ? 'bg-[color:var(--warning)]'
                                    : 'bg-[color:var(--error)]'
                              }`}
                            />
                            {plan.title}
                            <span className="text-[color:var(--text-muted)]">· {plan.status}</span>
                          </span>
                        ))}
                      </div>
                    ) : (
                      <div className="mt-2 text-[11px] text-[color:var(--text-muted)]">
                        No active plans
                      </div>
                    )}

                    {/* Latest status blurb */}
                    {latest_status && latest_status.highlights.length > 0 ? (
                      <div className="mt-3 rounded-md bg-white/5 px-4 py-3 text-sm">
                        <div className="font-[family-name:var(--font-mono)] text-[10px] uppercase tracking-wider text-[color:var(--text-muted)]">
                          Latest · {latest_status.as_of.split('T')[0]}
                        </div>
                        <ul className="mt-1.5 space-y-0.5">
                          {latest_status.highlights.slice(0, 3).map((h, i) => (
                            <li key={i} className="text-[color:var(--text-secondary)]">
                              {h}
                            </li>
                          ))}
                        </ul>
                        {latest_status.priorities.length > 0 ? (
                          <div className="mt-2">
                            <span className="font-[family-name:var(--font-mono)] text-[10px] uppercase tracking-wider text-[color:var(--text-muted)]">
                              Next:
                            </span>{' '}
                            <span className="text-sm text-[color:var(--text-secondary)]">
                              {latest_status.priorities[0]}
                            </span>
                          </div>
                        ) : null}
                      </div>
                    ) : null}
                  </Link>
                </li>
              ))}
            </ul>
          </div>
        ))}
      </div>
    </section>
  );
}
