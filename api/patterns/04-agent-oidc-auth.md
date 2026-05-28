# Pattern 04 — Agent OIDC auth

Mad Hare runs agents as Cloud Run workloads, each with its own GCP
service account. The API authenticates them via **Google OIDC ID
tokens** — no API keys, no shared secrets, no long-lived material.

## How the agent calls the API

```bash
gcloud auth print-identity-token \
  --impersonate-service-account=agent-conflux-dispatch@madhare-dev.iam.gserviceaccount.com \
  --audiences=https://mh-api.madhare.ai \
  --include-email
```

This produces a short-lived (1-hour) JWT signed by Google with the agent
SA as the subject. The agent attaches it as:

```
Authorization: Bearer <id-token>
```

`--include-email` is required because Google sometimes omits the SA email
from the ID token claims by default; the API needs it to look up the
principal.

## How the guard accepts it

`SessionGuard.canActivate` tries two paths:

```ts
// Path 1 — platform session JWT (human session cookie / Bearer).
const principal = await this.authService.verifySession(req);
if (principal) {
  req.principal = principal;
  req.tenantId = principal.tenant_id;
  return true;
}

// Path 2 — Google OIDC agent token.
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

The full guard is in [`samples/session.guard.ts`](../samples/session.guard.ts).

## What `verifyAgentOidc` does

1. **Extract the Bearer token.**
2. **JWKS-verify it** against Google's well-known JWKS endpoint
   (`https://www.googleapis.com/oauth2/v3/certs`). The JWKS client caches
   keys; verification is local after first fetch.
3. **Check `iss`** is `https://accounts.google.com`.
4. **Check `aud`** matches the configured audience (the API's public URL).
5. **Check `email_verified`** is `true`.
6. **Look up the principal** by SA email in the agent registry.
   Each agent SA is mapped to:
   - Its `tenant_id` (almost always the platform tenant — agents are
     platform-owned).
   - Its `roles` and `permissions`.

A successful verify produces an `AuthenticatedPrincipalV2` indistinguishable
in shape from a human principal. Downstream guards (`PermissionsGuard`,
`RolesGuard`) and the `TenantScopeInterceptor` don't know or care which
auth path produced it.

## Why this beats API keys

- **No rotation logic.** Google rotates its signing keys; the JWKS client
  picks up the new key on next fetch. The SA itself has no static
  material to rotate.
- **Instant revocation.** Disable the SA in IAM; the agent's next token
  request fails. Existing tokens expire within an hour.
- **No secrets in Secret Manager.** No `API_KEY_AGENT_*` to provision,
  audit, and clean up.
- **Identity is the SA, not a service.** When the agent is wrong, the
  audit log names the agent SA directly. No de-anonymization step.

## Why JWKS verify, not `tokeninfo`

`https://oauth2.googleapis.com/tokeninfo` is a per-request roundtrip to
Google's servers. JWKS verification is local — fetch keys once, cache,
verify in-process.

A misuse case for `tokeninfo` is "I don't trust my JWKS implementation."
Don't use Google's tokeninfo to compensate for that — use a vetted
JWT library (e.g. `jose` in Node, `google-auth-library` for Cloud-native
tooling) and verify locally.

## What the dev bridge does (and doesn't)

The same guard supports a **dev bridge**:

```ts
if (isDevBridgeEnabled()) {
  const devPrincipal = buildDevPrincipal(req);
  req.principal = devPrincipal;
  req.tenantId = devPrincipal.tenant_id;
  return true;
}
```

The bridge is **opt-in**: off unless `AUTH_DEV_BRIDGE=true` is set, and
**force-OFF in production** regardless. Every deployed environment
simply never sets the flag and therefore enforces the real auth gate —
an unset env can never accidentally expose the bypass. Every use emits
a WARN log.

The bridge belongs only in a developer's local `.env`. It exists because
spinning up Google OAuth for a local UI test is expensive; it does not
exist as a "convenience" path in any deployed environment.

## See also

- [`samples/session.guard.ts`](../samples/session.guard.ts)
- [Case study 3 — Agent platform](../../case-studies/03-agent-platform.md)
