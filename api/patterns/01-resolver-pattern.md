# Pattern 01 — The resolver

A **logical reference** is a durable identifier for a piece of governed
content — a document, a schema, a contract, a bundle. It does not name
the physical location; the **resolver** does that at request time.

## The URI shape

```
docs://<capability>/<class>/<path>
schema://<capability>/<class>/<path>@<version>
contract://<capability>/<path>@<version>
bundle://<capability>/<path>
```

`<capability>` is one of seven: `platform-engineering`,
`data-engineering`, `corpus-governance`, `infrastructure`,
`agent-operations`, `product-surface`, `operator-experience`. The full
URI scheme is in
[ADR-0035](../../infrastructure/architecture-decisions/adr-0035-uri-namespace.md).

Examples:

```
docs://corpus-governance/reference/document-contracts
schema://platform-engineering/runtime/runtime-event@v1
contract://agent-operations/bounded-context-package@v1
bundle://agent-operations/run/2026-05-16-abc123
```

## Why resolve at request time

A logical ref points at "the thing"; a physical URI points at "where the
thing is stored right now." The two should not be the same identifier
because:

- **Bucket layout changes.** When the bucket layout consolidated from
  ten legacy buckets to five capability-aligned ones, every physical URI
  changed. Every logical ref stayed the same.
- **Object versioning is content-addressed.** A logical ref doesn't
  carry a content hash; the resolver looks the current version up in the
  registry and produces a path that includes the hash.
- **Per-environment routing.** The same logical ref points at different
  physical objects in `dev`, `stage`, `prod`. The resolver is
  env-scoped; the caller doesn't have to be.

## Where it lives

The resolver is a service inside `mh-api`. It reads the **docs registry**
(`mh_docs` records keyed by logical ref) and produces a concrete GCS URI:

```
gs://<bucket>/<capability>/<class>/<path...>/sha256/<hash>/<object-name>
```

Where:

- `<bucket>` is the env-scoped capability-aligned bucket
  (`mh-governance-prod`, `mh-corpus-prod`, etc.) per ADR-0035.
- `<capability>` is the owning capability for *this object* (which can
  differ from the bucket's primary owner — e.g. an agent-defined contract
  lives in `mh-governance` but is owned by `agent-operations`).
- `sha256/<hash>` is content-addressed; the `<object-name>` is the
  human-readable filename.

## Signed URLs at the edge

For client downloads, the resolver produces a **signed URL** with a
short TTL. The client never sees the bucket name, the prefix grammar, or
the SA that signed the URL — just an opaque `https://storage.googleapis.com/...`
that expires.

For internal reads (within the platform), the resolver returns the bare
`gs://` URI and the caller reads it with its own SA's permissions.

## Why this pattern is worth pointing at

- **One naming scheme for the entire platform.** The web app, the API,
  Conflux, the docs site, and the corpus mirror all speak the same URI
  vocabulary.
- **Storage layout is a tuning knob, not a contract change.** The bucket
  layout could change again without touching any caller code.
- **Provenance traceability is structural.** Every chunk in the corpus
  has a logical ref → resolver-produced URI → source object on GCS chain
  that's reproducible from the registry.

## See also

- [ADR-0035 — URI namespace + bucket scheme](../../infrastructure/architecture-decisions/adr-0035-uri-namespace.md)
- [gcs-buckets module README](../../infrastructure/terraform-modules/gcs-buckets/README.md)
- [Corpus mirror — provenance](../../data-architecture/corpus-mirror.md)
