# Pattern 03 — Tenancy propagation

Tenant isolation in `mh-api` is **structural**, not advisory. The path:

```
1. Inbound request
   ↓
2. SessionGuard           — resolves principal → req.tenantId
   ↓
3. TenantScopeInterceptor — BEGIN; SET LOCAL app.tenant_id = ...
                            wraps the handler in AsyncLocalStorage
   ↓
4. Route handler          — calls a repo
   ↓
5. Repo                   — reads PoolClient from AsyncLocalStorage
                            issues SQL; RLS predicate uses app.tenant_id
   ↓
6. COMMIT / ROLLBACK      — connection returns to pool; setting falls off
```

`mh_api_runtime` is the Postgres role with **no `BYPASSRLS`**. So even
a bug that forgets to set `app.tenant_id` cannot leak — RLS evaluates
`tenant_id = NULL` as `UNKNOWN` and excludes the row.

## Three pieces

### 1. The guard sets `req.tenantId`

`SessionGuard.canActivate` resolves the principal via:

- **Path 1** — platform session JWT (human via Google OAuth + cookie).
- **Path 2** — Google OIDC agent token (service account impersonation).
- (Off-by-default dev bridge for local development — gated on
  `AUTH_DEV_BRIDGE=true` and force-OFF in production.)

On success, it writes `req.principal` and `req.tenantId` and returns
`true`. On failure it throws `UnauthorizedException`.

### 2. The interceptor opens a transaction and sets the GUC

The interceptor runs **after the guard** and **before the handler**.
It opens a transaction on the pg `Pool`, calls
`set_config('app.tenant_id', $1, true)`, and runs the handler inside an
`AsyncLocalStorage` context that holds the per-request `PoolClient`:

```ts
const client = await this.pool.connect();
try {
  await client.query('BEGIN');
  await client.query('SELECT set_config($1, $2, true)', ['app.tenant_id', tenantId]);

  const result = await new Promise((resolve, reject) => {
    runWithContext({ tenantId, correlationId, pgClient: client }, () => {
      firstValueFrom(next.handle()).then(resolve).catch(reject);
    });
  });

  await client.query('COMMIT');
  return result;
} catch (err) {
  await client.query('ROLLBACK');
  throw err;
} finally {
  client.release();
}
```

The full interceptor is in
[`samples/tenant-scope.interceptor.ts`](../samples/tenant-scope.interceptor.ts).

### 3. Repos read the per-request client

A repo doesn't acquire its own connection. It reads the client from
`AsyncLocalStorage` and issues SQL on it:

```ts
const { pgClient } = getContext()!;
const { rows } = await pgClient.query(
  `SELECT id, title FROM content.documents WHERE id = $1`,
  [id],
);
```

The RLS predicate on `content.documents` uses `current_setting('app.tenant_id', true)`,
which returns the value the interceptor set. The repo is tenant-agnostic;
isolation is the database's job.

## Why `set_config(..., true)` and not `SET LOCAL`

`SET LOCAL app.tenant_id = '...'` doesn't support parameterized queries.
You'd have to string-concatenate the UUID, which is an injection vector.
`set_config('app.tenant_id', $1, true)` is parameterized and
transaction-local — the `true` is what `LOCAL` does.

## Why `BEGIN`/`COMMIT` even for read-only requests

Two reasons:

1. **`SET LOCAL` requires it.** The setting must live in a transaction.
2. **Connection consistency.** Every query on this request runs on the
   same connection, so the RLS setting holds.

The read-only case is cheap — Postgres optimizes read-only transactions
that don't acquire write locks.

## What this is not

It's not a **multi-tenant cache layer**. The cache is keyed by
`(tenant_id, ...)` explicitly. The pattern protects the database; it
doesn't protect cache reads from being cross-tenant by accident — the
cache keys do that.

## See also

- [`samples/session.guard.ts`](../samples/session.guard.ts)
- [`samples/tenant-scope.interceptor.ts`](../samples/tenant-scope.interceptor.ts)
- [`samples/tenant-context.ts`](../samples/tenant-context.ts)
- [Data architecture — tenancy & RLS](../../data-architecture/tenancy-and-rls.md)
