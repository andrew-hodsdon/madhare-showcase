# ADR-0035 — Logical-ref namespace uses functional-capability categories; storage uses five capability-aligned buckets

> Excerpt from the canonical Mad Hare ADR set.

**Status:** Accepted (2026-05-16). Supersedes ad-hoc `conflux` / `platform`
namespace segments in prior `docs://`, `schema://`, `contract://`, and
`bundle://` URIs.

## Context

The consolidated docset uses typed logical references — `docs://`,
`schema://`, `contract://`, `bundle://` — as durable identifiers
independent of physical location. A resolver maps each ref to a concrete
GCS object URI at runtime.

Before this ADR, the namespace segment of those URIs was ad-hoc,
alternating between `conflux` (the product-runtime repo) and `platform`
(the operational governance repo). That convention was inherited from a
two-repo split and lost meaning after consolidation: many docs sat
ambiguously between the two scopes, and the URI namespace forced a binary
choice that didn't reflect actual ownership.

Likewise, the GCS bucket layout had several legacy buckets
(`conflux-agent-corpus`, `cnflx-bundles`, `cnflx-artifacts`,
`cnflx-exports`, plus a per-environment authority bucket) inherited from
prior implementation.

The platform is being rebuilt from the ground up. This is the moment to
fix both the namespace scheme and the bucket layout while change-control
overhead is low.

## Decision

### 1. Logical-ref namespace authority

The namespace segment of every typed logical reference uses one of seven
**functional capability categories**:

- `platform-engineering`
- `data-engineering`
- `corpus-governance`
- `infrastructure`
- `agent-operations`
- `product-surface`
- `operator-experience`

The same enum applies to all four URI schemes:

```
docs://<capability>/<class>/<path>
schema://<capability>/<class>/<path>@<version>
contract://<capability>/<path>@<version>
bundle://<capability>/<path>
```

Examples:

```
docs://corpus-governance/reference/document-contracts
schema://corpus-governance/registry/docs-registry@v1
schema://platform-engineering/runtime/runtime-event@v1
contract://agent-operations/bounded-context-package@v1
bundle://agent-operations/run/2026-05-16-abc123
```

The category in the URI is the durable owner of the artifact's authority.

### 2. Registry field: `owner` replaces `authority_scope`

The prior `authority_scope` field used two-tone values
(`product:conflux`, `operations:platform`, `infrastructure:platform`,
`historical`) that reflected the two-repo split and were no longer the
source of truth.

The replacement field is `owner`, with values from the seven-capability
enum. `owner` is derived from the URI's namespace segment, so the URI and
the record are consistent by construction.

The `historical` value (for archive content) survives as a distinct value
— historical artifacts have no live authority; they are retained for
audit.

### 3. Storage layout — five capability-aligned GCS buckets per environment

The legacy buckets are superseded by a five-bucket layout. Each
environment (`dev`, `stage`, `prod`) gets its own copy of the five.

| Bucket | Primary owner | Contents |
|---|---|---|
| `mh-governance-<env>` | corpus-governance | Registry snapshots, schemas, contracts, authority history events, change-control evidence. |
| `mh-corpus-<env>` | data-engineering + corpus-governance | Document content bytes, datasets, embeddings, training/eval data, generated derived content. |
| `mh-runtime-<env>` | agent-operations | Agent run bundles (immutable), state envelopes, checkpoints, context packages, activation snapshots. |
| `mh-logging-<env>` | operator-experience + agent-operations | Runtime traces, event streams, decision records, audit events, stdout/stderr captures. |
| `mh-external-<env>` | product-surface + platform-engineering | Public exports, web app assets, API response archives, customer-facing deliverables. |

Within each bucket the prefix grammar is:

```
gs://<bucket>/<capability>/<class>/<path...>/sha256/<hash>/<object-name>
```

Where `<capability>` is the owning capability for the specific object
(so an object in `mh-governance-prod` could be owned by `agent-operations`
if it's an agent-defined contract), and `<class>` mirrors the URI scheme
class (`docs`, `schemas`, `contracts`, `bundles`, `datasets`, `traces`,
etc.).

### 4. OLTP backend pin

Cloud SQL is the canonical relational backend (per ADR-0001). The
`alloydb` enum literal in two schema reference docs is renamed to
`cloudsql`. The data classification of which records used `alloydb` is
preserved by the registry's `origin_path` and `content_hash` fields.

## Consequences

### Immediate

- All registry records get re-tagged: `authority_scope` replaced with
  `owner`; the doc ref is re-derived using the capability namespace.
- Schema reference docs that use `alloydb` enum literal are updated to
  `cloudsql`.

### Downstream

- The resolver consumes the registry and produces `gs://...` URIs
  deterministically using the bucket and prefix rules above.
- New artifacts (web app, API, runtime) must declare their owner from the
  seven-capability enum at the moment they get a registry entry.

### Tradeoffs

- **One-time re-tag cost.** ~190 canonical records re-tagged. Heuristic
  mapping covers most; a small set needed human judgment. Mitigated by
  `origin_path` + content hash on every record, which makes the re-tag
  reversible.
- **Capability vs scope is now one axis, not two.** Some docs that
  previously carried a hybrid `operations:platform` tag had to land in
  one of the seven capabilities. The seven were chosen specifically to
  decompose the prior `operations:platform` umbrella along functional
  lines, so the loss of the umbrella is intentional.
- **Bucket count goes up** (5 instead of 1 authority bucket plus legacy
  product-named buckets). Mitigated by uniformity of the prefix grammar;
  resolver and ingest jobs operate on
  `(<bucket>, <capability>, <class>)` as parameters rather than
  special-casing per bucket.
