# Pattern 02 — One error shape, every response

Every error from `mh-api` — validation, unauthenticated, not found,
conflict, internal — comes back in the **same envelope** with a
**correlation ID**.

## The envelope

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
    "details": { "field_errors": [
      "body.title must be a string",
      "body.body must not be empty"
    ] }
  }
}
```

The envelope is a published contract — its YAML lives in
`canonical/schemas/error-envelope.v1.yaml` and the TypeScript type comes
from there.

## Why a constrained `code` enum

The HTTP status carries the rough class; the `code` carries the specific
failure mode the API knows about:

- `unauthenticated` — no valid session/token
- `tenant_required` — session valid, tenant context missing
- `forbidden` — authenticated but not authorized for this resource
- `not_found` — the URL resolved nothing
- `conflict` — a state precondition failed (idempotency mismatch, etc.)
- `validation_error` — input failed semantic validation
- `schema_validation_error` — input failed shape validation
- `rate_limited` — `429`
- `internal_error` — anything the API couldn't classify

The web app and the agent SDK switch on `code`, not on HTTP status. The
HTTP status is for HTTP clients (curl, browsers, CDN); `code` is for
client code.

## How it's implemented

A single `@Catch()` filter at the Nest app root:

1. **Maps `HttpException` status to a `code`.** The mapping is
   exhaustive; `default` is `internal_error`.
2. **Extracts `class-validator` field errors.** When the status is `400`
   and the response body has a `message` array, the array is moved to
   `details.field_errors` and the code is `schema_validation_error`.
3. **Looks up the correlation ID** from the per-request `AsyncLocalStorage`
   context, or mints a new UUID if absent (the correlation middleware
   runs before this filter but is bypassed for some early-failure paths).
4. **Logs unhandled exceptions** with the correlation ID, so the log
   line and the client's response are joinable.
5. **Sets the JSON response.**

The full filter is in
[`samples/error-envelope.filter.ts`](../samples/error-envelope.filter.ts).

## Why the schema_ref / owner / contract_type fields

Every wire shape in the platform carries the same four-field header:

```ts
schema_version: 'v1'
schema_ref:     'schema://<capability>/<class>/<path>@<version>'
contract_type:  'error-envelope'  // or 'authenticated-principal', etc.
owner:          'platform-engineering'
```

Three reasons:

1. **Schema evolution.** A client can switch on `schema_version` to
   handle a v2 alongside a v1.
2. **Ownership traceability.** When something on the wire is broken, the
   `owner` field names the capability that owns the contract. Useful when
   N services emit a shape and only one of them is wrong.
3. **Wire-level discoverability.** A response carries its own
   `schema_ref` URI; an operator can fetch the schema and validate the
   payload offline.

## See also

- [`samples/error-envelope.filter.ts`](../samples/error-envelope.filter.ts)
- [Pattern 05 — Contract-driven controllers](./05-contract-driven-controllers.md)
