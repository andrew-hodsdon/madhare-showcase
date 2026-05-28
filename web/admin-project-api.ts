/**
 * Project API client — thin fetch wrapper for GET /v1/projects/* and
 * GET /v1/admin/projects on mh-api.
 *
 * All reads are server-side (Next.js Server Components). Mutations are
 * called from client components via the route-handler proxy at /api/v1/projects/*.
 *
 * Session is forwarded automatically by `mhApiFetch` — the `mh_session`
 * cookie carries tenant and identity; no `x-debug-*` header is sent.
 * Tenant is resolved by mh-api's SessionGuard from the session principal
 * (ADR-0045 §8) — the web app sends no tenant header.
 */

import type {
  ProjectDashboardV1,
  ProjectDashboardEntry,
  ProjectDetailV1,
  PlanDetailV1,
  WorkItemV1,
} from '@mh/types/project';
import { mhApiFetch } from '@madhare/web-auth/fetch';

async function apiFetch<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await mhApiFetch(path, {
    ...init,
    headers: {
      'Content-Type': 'application/json',
      ...(init?.headers ?? {}),
    },
  });
  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`mh-api ${res.status} ${path}: ${body}`);
  }
  return res.json() as Promise<T>;
}

// ── Cross-tenant admin types ──────────────────────────────────────────────

/**
 * Tenant identity added to each entry in the admin cross-tenant list.
 * Shape mirrors AdminProjectDashboardEntry in mh-api.
 */
export interface TenantInfo {
  tenant_id: string;
  tenant_slug: string;
  tenant_display_name: string;
}

export interface AdminProjectDashboardEntry extends ProjectDashboardEntry {
  tenant: TenantInfo;
}

export interface AdminProjectDashboardV1 {
  projects: AdminProjectDashboardEntry[];
}

// ── Server-side reads ─────────────────────────────────────────────────────

export async function getDashboard(): Promise<ProjectDashboardV1> {
  return apiFetch<ProjectDashboardV1>('/v1/projects');
}

/**
 * Cross-tenant project list — GET /v1/admin/projects.
 * Requires `admin` role. The session principal carries `tenant_scope: ['*']`
 * for admin; no additional header is needed.
 */
export async function getAdminDashboard(): Promise<AdminProjectDashboardV1> {
  return apiFetch<AdminProjectDashboardV1>('/v1/admin/projects');
}

/**
 * Fetch the detail for a single project.
 */
export async function getProjectDetail(id: string): Promise<ProjectDetailV1> {
  return apiFetch<ProjectDetailV1>(`/v1/projects/${id}`);
}

/**
 * Fetch the detail for a single plan within a project.
 */
export async function getPlanDetail(id: string, planKey: string): Promise<PlanDetailV1> {
  return apiFetch<PlanDetailV1>(`/v1/projects/${id}/plans/${planKey}`);
}

// ── Mutation helpers (called from route handlers) ─────────────────────────

export async function patchWorkItem(
  projectId: string,
  itemId: string,
  body: Partial<Pick<WorkItemV1, 'status' | 'notes' | 'next_action'>>,
): Promise<WorkItemV1> {
  return apiFetch<WorkItemV1>(`/v1/projects/${projectId}/work-items/${itemId}`, {
    method: 'PATCH',
    body: JSON.stringify(body),
  });
}

export async function patchPlanStatus(
  projectId: string,
  planKey: string,
  status: string,
): Promise<void> {
  await apiFetch(`/v1/projects/${projectId}/plans/${planKey}`, {
    method: 'PATCH',
    body: JSON.stringify({ status }),
  });
}

export async function postStatusReport(
  projectId: string,
  body: { highlights: string[]; priorities: string[]; plan_id?: string; as_of?: string },
): Promise<void> {
  await apiFetch(`/v1/projects/${projectId}/status-reports`, {
    method: 'POST',
    body: JSON.stringify(body),
  });
}
