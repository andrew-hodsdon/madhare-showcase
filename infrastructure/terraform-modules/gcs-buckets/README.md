# gcs-buckets · Terraform module

The **five capability-aligned GCS buckets** per environment, per ADR-0035.

## The buckets

| Bucket | Primary owner capability | Contents |
|---|---|---|
| `mh-governance-<env>` | corpus-governance | Schemas, contracts, governance history, document bodies |
| `mh-corpus-<env>` | data-engineering | Datasets and the ingested corpus |
| `mh-runtime-<env>` | agent-operations | Agent runtime bundles, state snapshots, checkpoints |
| `mh-logging-<env>` | operator-experience | Tiered log storage |
| `mh-external-<env>` | product-surface | Public deliverables, exports |

The `capability` label on each bucket is the primary-owner capability —
not `"infrastructure"`. Cost and access reporting then attributes the
bucket to the team that owns its data.

## Common posture (every bucket)

- **Uniform bucket-level access** — no per-object ACLs.
- **Public access prevention** — `enforced`. Never accidentally public.
- **Versioning ON** — operational recovery.
- **Lifecycle: delete noncurrent versions older than 90 days** — the
  live object is never deleted by lifecycle, only by an explicit delete.
- **`force_destroy = false`** — `terraform destroy` fails loud on a
  non-empty bucket.

## Prefix grammar

The bucket layout is writer-enforced, not bucket-configured:

```
gs://<bucket>/<capability>/<class>/<path...>/sha256/<hash>/<object-name>
```

Where:

- `<capability>` is the owning capability for *this specific object*
  (which can differ from the bucket's primary owner — e.g. an
  agent-defined contract lives in `mh-governance` but is owned by
  `agent-operations`).
- `<class>` mirrors the URI scheme class (`docs`, `schemas`, `contracts`,
  `bundles`, `datasets`, `traces`, ...).
- `sha256/<hash>` is content-addressed; the `<object-name>` is human-readable.

Resolver and ingest jobs operate on `(<bucket>, <capability>, <class>)`
as parameters rather than special-casing per bucket.

## See also

- [ADR-0035 — URI namespace + bucket scheme](../../architecture-decisions/adr-0035-uri-namespace.md)
