# Tenancy & RLS — one path, all the way down

Mad Hare uses **row-level tenancy** from day one. Every multi-tenant table
has `tenant_id uuid not null` and Row Level Security enforces isolation.

## The model

### Canonical registry

The canonical tenant registry is `mh_app.public.tenants`. Tenant UUIDs are
stable across all four logical databases (no cross-DB foreign keys; just
shared UUIDs).

The platform itself is tenant id `00000000-0000-0000-0000-000000000001`
(slug `madhare`). It's the "tenant" that owns platform-level data —
internal projects, internal users, internal audit — so the same RLS
policy that protects client tenants also keeps platform data scoped.

### RLS policy

Every multi-tenant table has RLS enabled with a policy of the form:

```sql
ALTER TABLE content.documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON content.documents
  USING (tenant_id = current_setting('app.tenant_id', true)::uuid);
```

The `true` in `current_setting` returns `NULL` instead of raising if
`app.tenant_id` is unset. The RLS predicate then evaluates `tenant_id = NULL`
to `UNKNOWN` and the row is excluded — so an unset `app.tenant_id`
produces zero rows, not a query error. That's the correct failure mode:
the API runs forwards through "no rows" cleanly; it does not run
forwards through "RLS bypassed."

### Two roles, two disciplines

| Role | BYPASSRLS | Used for |
|---|---|---|
| `mh_api_runtime` | **no** | runtime DML; per-request tenant context required |
| `mh_api_migrator` | yes | DDL, grants, bulk migration |

Application code on the request path **always** runs as the runtime role.
Migrations run as the migrator role from a separate workload (the
migrator Cloud Run job), never from `mh-api` itself.

This is the structural protection: even a bug in `mh-api` that forgets to
set `app.tenant_id` cannot leak cross-tenant data — RLS is on, BYPASSRLS
is off.

## How the API propagates the tenant

Three pieces:

1. **`SessionGuard`** resolves the principal from the session cookie or
   the Bearer token (platform JWT or Google OIDC agent token). It writes
   `req.tenantId` from `principal.tenant_id`.
2. **`TenantScopeInterceptor`** runs before the route handler:
   - Acquires a connection from the pg `Pool`.
   - `BEGIN`.
   - `SELECT set_config('app.tenant_id', $1, true)` — `true` makes it
     `LOCAL` to this transaction.
   - Runs the handler inside an `AsyncLocalStorage` context so every
     repo call shares the same `PoolClient` and the same `app.tenant_id`.
   - `COMMIT` on success, `ROLLBACK` on error.
3. **Repo calls** read the per-request client from `AsyncLocalStorage`
   and use it. They never acquire their own connection.

The interceptor is in the API section:
[`api/samples/tenant-scope.interceptor.ts`](../api/samples/tenant-scope.interceptor.ts).

### Why `SET LOCAL` and `set_config(..., true)`

- `SET LOCAL` doesn't support parameterized queries — you'd have to
  string-concatenate the UUID, which is an injection vector.
- `set_config('app.tenant_id', $1, true)` is parameterized AND
  transaction-local. The `true` is what `SET LOCAL` does in the
  configuration-function form.

The setting falls off at `COMMIT` or `ROLLBACK`. The connection returns
to the pool clean.

## Future paths preserved

The row-level model is the floor. Stronger isolation is additive:

- **Schema-per-tenant.** Create `tenant_acme.documents`, repoint queries
  by tenant. `tenant_id` row-level remains as the safety net.
- **Database-per-tenant.** Create a new logical database — same DDL.
- **Instance-per-tenant.** Provision a separate Cloud SQL instance for
  contractually-isolated clients. Identical schema; tenant-1 there is the
  only tenant.

None of these require a data migration — the same DDL bundle works at
every level of isolation.

## Validation

The architecture is ready for cutover when:

- Every logical database exists in Cloud SQL with its DDL applied.
- RLS policies are enforced on every multi-tenant table (verified by a
  test that runs as `mh_api_runtime` without `app.tenant_id` set and
  observes **zero rows**).
- A document published in `mh_docs_dev` produces a `corpus.documents` row
  in `mh_conflux_dev` within the SLA.
