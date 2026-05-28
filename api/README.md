# API patterns — mh-api

`mh-api` is the platform's only runtime service with direct relational
access. It's a NestJS app fronting Cloud SQL (over the Cloud SQL Auth
Proxy / private IP) and the five GCS buckets. Every other service —
agents, webhooks, the migrator job — goes through it.

## What's here

| File | What it covers |
|---|---|
| [`patterns/01-resolver-pattern.md`](./patterns/01-resolver-pattern.md) | The logical-ref → physical-storage resolver (URI namespace from ADR-0035) |
| [`patterns/02-error-envelope.md`](./patterns/02-error-envelope.md) | One error shape for the entire API, with correlation IDs |
| [`patterns/03-tenancy-propagation.md`](./patterns/03-tenancy-propagation.md) | Session → request → Postgres `app.tenant_id` per-transaction |
| [`patterns/04-agent-oidc-auth.md`](./patterns/04-agent-oidc-auth.md) | Two auth paths in one guard — human session JWT and Google OIDC agent tokens |
| [`patterns/05-contract-driven-controllers.md`](./patterns/05-contract-driven-controllers.md) | DTOs derived from canonical schemas, OpenAPI generation, idempotency, pagination |
| [`samples/`](./samples/) | The actual NestJS code |

## Samples

| File | Notes |
|---|---|
| [`samples/docs.controller.ts`](./samples/docs.controller.ts) | Doc ingest + bulk ingest + job-status polling. Permissions guard, tenant interceptor, cursor pagination, async-202 dispatch. |
| [`samples/session.guard.ts`](./samples/session.guard.ts) | `SessionGuard` + `OptionalSessionGuard`. Two auth paths (platform JWT + Google OIDC agent); opt-in dev bridge that is off by default. |
| [`samples/tenant-scope.interceptor.ts`](./samples/tenant-scope.interceptor.ts) | Per-request transaction, `set_config('app.tenant_id', ...)`, `AsyncLocalStorage` propagation for repos. |
| [`samples/tenant-context.ts`](./samples/tenant-context.ts) | The `AsyncLocalStorage` holder — tenant id, correlation id, per-request `PoolClient`. |
| [`samples/error-envelope.filter.ts`](./samples/error-envelope.filter.ts) | The Nest exception filter that maps every error to one envelope shape. |

## Posture

- **Contract first.** Request and response shapes live in
  `canonical/schemas/` as YAML; the API's DTOs and the web client's types
  are generated from them. The API and the web app cannot disagree about
  the wire shape.
- **Tenant context is structural, not advisory.** It lives in the
  Postgres transaction via `SET LOCAL`; it lives in the request via
  `AsyncLocalStorage`; the `mh_api_runtime` role has no `BYPASSRLS`. A
  bug that forgets the tenant produces zero rows, not a leak.
- **One error shape.** Every error from the API — validation,
  unauthenticated, not found, internal — comes back in the same envelope
  with a correlation ID. Logs and responses are joinable.
- **No paste-from-a-human secrets on the agent path.** Agents authenticate
  with Google OIDC ID tokens minted from their own service account.
  Short-lived, JWKS-verified, revoked on SA disable.
