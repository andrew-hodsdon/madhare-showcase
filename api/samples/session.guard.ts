// SessionGuard / OptionalSessionGuard — A-17 (Plan 010). Replaces
// `admin-bearer.guard.ts` (ADR-0040) AND `common/mock-tenant.guard.ts`.
//
// SessionGuard (required-session):
//   1. Reads the platform session JWT from the HttpOnly session cookie
//      (`AUTH_COOKIE_NAME`). An `Authorization: Bearer <jwt>` header is also
//      accepted for non-browser/service callers.
//   2. Calls AuthService.verifySession(); on null → throws
//      UnauthorizedException({ code: 'unauthenticated' }) — wire-compatible
//      with the ADR-0040 stub it replaces.
//   3. On success: attaches the resolved `AuthenticatedPrincipalV2` to
//      `req.principal` AND sets `req.tenantId` from `principal.tenant_id`.
//      This is the real tenant-resolution path: TenantScopeInterceptor keeps
//      reading `req.tenantId` unchanged — only its source moves from the
//      `x-debug-tenant-id` mock header to the authenticated session.
//
// OptionalSessionGuard (anonymous-admitting):
//   Same JWT resolution, but a missing/invalid session is NOT an error — it
//   leaves `req.principal` undefined and returns true. The handler then
//   treats `principal === undefined` as anonymous (no roles, no
//   permissions). This is the guard the docs-render controller uses so
//   public docs stay open while restricted docs and the nav filter can
//   still read the principal. It NEVER sets `req.tenantId` (docs are
//   tenant-agnostic).
//
// DEV BRIDGE (AUTH_DEV_BRIDGE):
//   When AUTH_DEV_BRIDGE=true is explicitly set (and NODE_ENV is not
//   'production'), a request that carries no valid real session is admitted
//   as a dev admin principal. Tenant is resolved from the `x-debug-tenant-id`
//   request header (matching the MockTenantGuard/MockAdminGuard convention);
//   fallback to the madhare platform tenant if the header is absent.
//
//   The bridge is OPT-IN: it is OFF unless AUTH_DEV_BRIDGE=true is set, and it
//   is force-OFF in production regardless. Every deployed environment (GCP
//   dev/stage/prod) simply never sets the flag and therefore enforces the real
//   auth gate — an unset env can never accidentally expose the bypass. The flag
//   belongs only in a developer's local .env. Every use emits a WARN log so it
//   cannot silently reach a non-local environment.
//
// Apply:
//   - Fully-gated surface : `@UseGuards(SessionGuard)` (+ RolesGuard for
//     role-specific routes). Run order: SessionGuard before RolesGuard.
//   - Mixed surface (docs) : `@UseGuards(OptionalSessionGuard)`; the handler
//     / service branches on `req.principal`.
import {
  CanActivate,
  ExecutionContext,
  Injectable,
  Logger,
  UnauthorizedException,
} from '@nestjs/common';
import { Request } from 'express';

import type { AuthenticatedPrincipalV2 } from '@mh/types/auth';
import { AuthService } from './auth.service';

declare module 'express' {
  interface Request {
    // The resolved principal, or undefined for an anonymous caller. It
    // carries both layers: `roles[]` and the effective `permissions[]` set.
    // Downstream guards and the docs visibility filter treat `undefined` as
    // anonymous (no roles, no permissions).
    principal?: AuthenticatedPrincipalV2;
    // The active tenant id for this request. Set by SessionGuard from the
    // authenticated principal, replacing the `x-debug-tenant-id` mock header
    // (MockTenantGuard, ADR-0040 / retired in A-17). Consumed by
    // TenantScopeInterceptor and ProjectScopeInterceptor.
    tenantId?: string;
  }
}

// ── Dev bridge helpers ─────────────────────────────────────────────────────

// Returns true ONLY when the dev bridge is explicitly opted into. Opt-in by
// design: any environment that does not set AUTH_DEV_BRIDGE=true — which is
// every deployed environment, including GCP dev/stage/prod — gets the real
// auth gate. Production is force-OFF even if the flag is set by mistake.
function isDevBridgeEnabled(): boolean {
  if (process.env['NODE_ENV'] === 'production') return false;
  return process.env['AUTH_DEV_BRIDGE'] === 'true';
}

const DEV_BRIDGE_LOGGER = new Logger('SessionGuard[dev-bridge]');

// Synthesise a dev admin principal. Tenant resolved from `x-debug-tenant-id`
// so client-project drill-down works without extra config. tenant_scope ['*']
// signals wildcard admin scope.
function buildDevPrincipal(req: Request): AuthenticatedPrincipalV2 {
  const tenantId =
    (req.headers['x-debug-tenant-id'] as string | undefined) ??
    '00000000-0000-0000-0000-000000000001';

  DEV_BRIDGE_LOGGER.warn(
    `[DEV BRIDGE] admitting request without real session — tenant=${tenantId} ` +
      `path=${(req as { path?: string }).path ?? '?'}. ` +
      `Active only because AUTH_DEV_BRIDGE=true — never set this flag in a deployed environment.`,
  );

  return {
    schema_version: 'v2',
    schema_ref: 'schema://platform-engineering/auth/authenticated-principal@v2',
    contract_type: 'authenticated-principal',
    owner: 'platform-engineering',
    subject: 'dev-bridge',
    email: 'dev-bridge@localhost',
    name: 'Dev Bridge',
    roles: ['admin'],
    permissions: [
      'platform:admin',
      'docs:author',
      'content:write',
      'ingest:dispatch',
      'account:manage',
    ],
    tenant_id: tenantId,
    tenant_scope: ['*'],
  };
}

// ── Guards ─────────────────────────────────────────────────────────────────

@Injectable()
export class SessionGuard implements CanActivate {
  constructor(private readonly authService: AuthService) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const req = ctx.switchToHttp().getRequest<Request>();

    // Path 1 — platform session JWT (human user via Google OAuth / cookie).
    const principal = await this.authService.verifySession(req);
    if (principal) {
      req.principal = principal;
      req.tenantId = principal.tenant_id;
      return true;
    }

    // Path 2 — Google OIDC agent token (GCP service account impersonation).
    // Only attempted when there is a Bearer token that was not a valid session JWT.
    // The Bearer token check is cheap; verifyAgentOidc does the JWKS verification.
    if (this.authService.extractBearerToken(req)) {
      const agentPrincipal = await this.authService.verifyAgentOidc(req);
      if (agentPrincipal) {
        req.principal = agentPrincipal;
        req.tenantId = agentPrincipal.tenant_id;
        return true;
      }
    }

    // No valid session or OIDC token — fall back to dev bridge before rejecting.
    if (isDevBridgeEnabled()) {
      const devPrincipal = buildDevPrincipal(req);
      req.principal = devPrincipal;
      req.tenantId = devPrincipal.tenant_id;
      return true;
    }

    throw new UnauthorizedException({
      code: 'unauthenticated',
      message: 'No valid session. Sign in at /v1/auth/login.',
    });
  }
}

@Injectable()
export class OptionalSessionGuard implements CanActivate {
  constructor(private readonly authService: AuthService) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const req = ctx.switchToHttp().getRequest<Request>();
    const principal = await this.authService.verifySession(req);
    if (principal) {
      req.principal = principal; // else leave undefined — anonymous caller
      return true;
    }

    // Dev bridge: populate an optional principal for dev consumers, but never
    // reject — OptionalSessionGuard never throws.
    if (isDevBridgeEnabled()) {
      req.principal = buildDevPrincipal(req);
    }

    return true; // never rejects
  }
}
