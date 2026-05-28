# Case Study 3 — Agent platform: Conflux, OIDC, dispatch, run logs

## The problem

Mad Hare ships **Conflux**, an agent-runtime product. Agents need to:

1. **Authenticate to the platform** without paste-from-a-human JWT tokens
   — they live as Cloud Run / Cloud Run Job workloads with GCP service
   account identities.
2. **Run inside the same tenant context as the user who dispatched them** —
   row-level security still applies; the agent shouldn't see other
   tenants' data.
3. **Stream live state** to a UI during execution.
4. **Leave a durable, queryable record** after execution that survives the
   agent process going away.
5. **Be dispatchable async** for long-running work, with caller-controlled
   state IDs so the next agent run can resume.

## Auth — Google OIDC service-account tokens

Every agent is a GCP service account. Each one calls `mh-api` with a
short-lived OIDC ID token minted by Google for its own SA:

```bash
gcloud auth print-identity-token \
  --impersonate-service-account=agent-conflux-dispatch@madhare-dev.iam.gserviceaccount.com \
  --audiences=https://mh-api.madhare.ai \
  --include-email
```

The API's `SessionGuard` checks two auth paths:

1. **Platform session JWT** — for humans signed in via Google OAuth (cookie
   or `Authorization: Bearer`).
2. **Google OIDC agent token** — for service accounts impersonating their
   own identity. JWKS-verified against Google's signing keys; the SA email
   is the principal.

```ts
// SessionGuard.canActivate, simplified.
const principal = await this.authService.verifySession(req);
if (principal) {
  req.principal = principal;
  req.tenantId = principal.tenant_id;
  return true;
}

if (this.authService.extractBearerToken(req)) {
  const agentPrincipal = await this.authService.verifyAgentOidc(req);
  if (agentPrincipal) {
    req.principal = agentPrincipal;
    req.tenantId = agentPrincipal.tenant_id;
    return true;
  }
}

throw new UnauthorizedException({ code: 'unauthenticated', ... });
```

The full guard is in [`api/samples/session.guard.ts`](../api/samples/session.guard.ts).

### Why OIDC tokens, not API keys

API keys would have required a separate issuance, rotation, and revocation
story — and they would have lived in Secret Manager indefinitely. OIDC
tokens are short-lived (1 hour), signed by Google's well-known JWKS, and
revoked the instant the underlying SA is disabled. No bespoke rotation
code; no long-lived secrets in storage.

## Tenancy propagation — one path, all the way down

Once the guard sets `req.tenantId`, the `TenantScopeInterceptor` runs
*before the route handler* and:

1. Acquires a connection from the pg `Pool`.
2. `BEGIN`.
3. `SELECT set_config('app.tenant_id', $1, true)` — `true` makes it
   transaction-local.
4. Runs the handler inside an `AsyncLocalStorage` context so every
   downstream repository call shares the same client + the same RLS
   setting.
5. `COMMIT` (or `ROLLBACK` on error) + `release()`.

```ts
private async runInTx(tenantId, correlationId, next) {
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
}
```

This means every SQL query in the route — whether it's hand-rolled or
through a repo class — runs with `app.tenant_id` set. RLS policies do the
rest. No path inside the API can leak across tenants without explicitly
escalating to the `BYPASSRLS` migrator role.

The interceptor is in
[`api/samples/tenant-scope.interceptor.ts`](../api/samples/tenant-scope.interceptor.ts).

## Run logs — live state + durable record

Two tables, two disciplines (covered in detail in
[case study 2](./02-tiered-data-architecture.md)):

- **`runtime.runs`** — mutable run summary, kept forever in Postgres.
  Status, timing, outcome, caller-provided `state_id` for agent memory.
- **`runtime.run_log_events`** — immutable, INSERT-only, partitioned daily.
  7-day hot window; partitions archived to BigQuery and dropped from
  Postgres.

Live Conflux UI streams from Postgres only — `(run_id, seq)` index, with
`LISTEN/NOTIFY` for push semantics. Past-window queries hit BigQuery
through the same query interface.

## Dispatch — live sessions vs async runs

Conflux supports two dispatch modes:

- **Live sessions** — the caller holds an SSE connection while the agent
  runs and consumes streamed events in real time.
- **Async dispatch** — the caller posts a dispatch request, gets a
  `run_id` back, and the agent runs to completion. On completion, a
  webhook fires to a caller-supplied URL with the final state.

Both modes share the same `runs` row and the same `run_log_events` stream.
The async webhook payload includes the `state_id`, so the next run from
the same caller can resume from the prior state — caller-controlled memory
instead of a Mad Hare-side session table.

## Error envelope — one shape, all errors

Every error from `mh-api` — validation failure, unauthenticated, not
found, internal — comes back in the same envelope:

```json
{
  "schema_version": "v1",
  "schema_ref": "schema://platform-engineering/platform/error-envelope@v1",
  "contract_type": "error-envelope",
  "owner": "platform-engineering",
  "error": {
    "code": "schema_validation_error",
    "message": "Request validation failed.",
    "correlation_id": "9f2c9a13-…",
    "details": { "field_errors": ["body.title must be a string", …] }
  }
}
```

Implemented as a single `ErrorEnvelopeFilter` in NestJS that:

- Maps `HttpException` status codes to a constrained `code` enum.
- Extracts `class-validator` field errors into `details.field_errors`.
- Looks up the correlation ID from the tenant context, or mints one.
- Logs unhandled exceptions with the correlation ID so logs and responses
  are joinable.

[Full filter in `api/samples/error-envelope.filter.ts`](../api/samples/error-envelope.filter.ts).

## What this got us

- Agents authenticate with zero secret rotation logic — Google handles
  signing keys and revocation.
- Tenant isolation is enforced at the database level, not at the
  application level — the API can have a bug and still not cross tenants.
- The run log model survives the agent runtime crashing — live state goes
  to a durable, archived event stream, not a process-local queue.
- Every error is one shape, with a correlation ID that joins logs and the
  user-visible response.

## What to read next

- [`api/patterns/`](../api/patterns/) — the per-pattern walkthroughs
- [`api/samples/`](../api/samples/) — the controller, guard, interceptor,
  and filter as they exist in `mh-api`
