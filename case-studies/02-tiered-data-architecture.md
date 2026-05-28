# Case Study 2 — Tiered data architecture: Cloud SQL + BigQuery + GCS

## The problem

Mad Hare has five data domains with very different access shapes:

| Domain | Access shape |
|---|---|
| Users, tenants, sessions, billing | OLTP — low-latency, transactional |
| Headless CMS (docs, sites) | OLTP for metadata + nav, large blobs for bodies |
| Agent run logs | Append-heavy, mostly recent, occasionally analytical |
| Agent corpus | Vector search + provenance — RAG hot path |
| Audit | Append-only, queried rarely, retained long |

The prior posture was a single AlloyDB instance running all of it. AlloyDB
was vanilla OLTP paying a premium — none of its differentiators (columnar
engine, ScaNN, read pools) were in use. Four of five domains had zero
AlloyDB benefit.

## The shape I designed

Three tiers, one per access shape, with a clear rule for where new data
lands:

| Tier | Service | Role |
|---|---|---|
| Hot | Cloud SQL Postgres 17 Enterprise | Transactional source of truth, low-latency |
| Analytical | BigQuery | Append-heavy logs, large datasets, pay-per-scan |
| Object | Google Cloud Storage | Raw artifacts, document bodies, exports |

**Principle:** BigQuery is *additive* to Postgres, never a replacement for
the hot path. Login traffic never goes to BigQuery.

### Four logical databases on one instance

One Cloud SQL instance, four logical databases — a deliberate split that
makes the "no second migration" promise mechanically true:

| Database | Owns |
|---|---|
| `mh_app` | users, tenants, sessions, api keys, subscriptions, feature flags, audit |
| `mh_docs` | documentation CMS (multi-tenant), public docs site + Conflux reference reads |
| `mh_sites` | headless sites CMS (multi-tenant), marketing + product + managed-site content |
| `mh_conflux` | agent runtime + registry + bundles + evals + audit + corpus (centralized vector store) |

Each database also has a `_dev` rehearsal mirror in the same instance
(`mh_app_dev`, etc.) — same DDL, used for migration rehearsal.

Per-database, the schema layout follows a consistent pattern: a `content`
or `runtime` schema for live data, a `taxonomy`/`media`/`workflow` schema
for cross-cutting concerns, and an `audit` schema partitioned daily and
archived to BigQuery.

[Full topology in `data-architecture/4-database-topology.md`](../data-architecture/4-database-topology.md).

### Row-level tenancy from day one

Every multi-tenant table has `tenant_id uuid not null`, and Row Level
Security is enabled on every multi-tenant table with a policy of the form:

```sql
USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
```

The API runs as `mh_api_runtime` (no `BYPASSRLS`) and sets
`app.tenant_id` per transaction:

```sql
SET LOCAL app.tenant_id = '<uuid>'
```

`mh_api_migrator` is a separate role with `BYPASSRLS` for DDL and bulk
loads. Application code never runs as the migrator role on the request
path.

The wire-side mechanism — how the API resolves the tenant from a session
and injects it into Postgres — is in
[`data-architecture/tenancy-and-rls.md`](../data-architecture/tenancy-and-rls.md).

### Run logs split into two tables, two disciplines

Conflux agent run logs were the first stress test of the tiered model. Two
tables, two disciplines:

1. **`runtime.run_log_events`** — immutable, INSERT-only, partitioned daily
   by `created_at`. 7-day hot window in Postgres; daily partitions archived
   to BigQuery and dropped from Postgres.
2. **`runtime.runs`** — mutable run summary (status, timing, outcome).
   Small. Stays in Postgres forever. The only table that gets updated.

Live Conflux UI streams events from Postgres only (`(run_id, seq)` index,
LISTEN/NOTIFY). Past-window queries go to BigQuery.

Archive job invariants:

- Events are append-only — `INSERT` only on the source.
- Archive = **copy → verify → drop**. Never drop before verify.
- Batch load to BigQuery, never streaming.
- Never modify a closed BigQuery partition (preserves automatic aging into
  long-term storage at ~50% cheaper).

### Centralized corpus, mirrored from content

The corpus (the thing Conflux retrieves from) is **centralized in
`mh_conflux.corpus`** and mirrored from the content databases. When a
document is published in `mh_docs` or `mh_sites`, an `audit.events` row is
written. A mirror worker inside `mh-api` consumes those events and writes
chunks + embeddings into `mh_conflux.corpus`.

Provenance is preserved on every corpus row:

```
source_db          'mh_docs' | 'mh_sites' | 'external'
source_schema      'content' | ...
source_table       'documents' | 'pages' | 'page_versions'
source_row_id      → the source primary key
source_version_id  → the specific immutable version snapshot
content_hash       → matches the source for drift detection
```

The agent queries one vector store; provenance always points back to a
specific source row. See
[`data-architecture/corpus-mirror.md`](../data-architecture/corpus-mirror.md).

### GCS layout — five capability-aligned buckets per env

I rejected the inherited "one bucket per product feature" GCS layout
(`cnflx-bundles`, `cnflx-artifacts`, etc.) and replaced it with five
buckets per environment, each aligned to a functional capability:

| Bucket | Primary owner | Contents |
|---|---|---|
| `mh-governance-<env>` | corpus-governance | Schemas, contracts, document bodies |
| `mh-corpus-<env>` | data-engineering | Datasets, ingested corpus |
| `mh-runtime-<env>` | agent-operations | Agent run bundles, checkpoints |
| `mh-logging-<env>` | operator-experience | Tiered log storage |
| `mh-external-<env>` | product-surface | Public exports, web app assets |

Same prefix grammar in every bucket:

```
gs://<bucket>/<capability>/<class>/<path...>/sha256/<hash>/<object-name>
```

Resolver and ingest jobs operate on `(<bucket>, <capability>, <class>)` as
parameters rather than special-casing per bucket. The full ADR is in
[`infrastructure/architecture-decisions/adr-0035-uri-namespace.md`](../infrastructure/architecture-decisions/adr-0035-uri-namespace.md).

## What this got us

- **One migration, not two.** When a client needs hard isolation, we
  provision a separate Cloud SQL instance running the same DDL bundle —
  no schema changes. Tenant-1 there is the only tenant.
- **A clean future path to AlloyDB.** If the corpus path outgrows
  pgvector, we move just that domain to a purpose-built AlloyDB cluster.
  Schema, embedding pipeline, and RRF query logic port directly.
- **~35–60% lower compute cost than AlloyDB** for the same OLTP workload.
- **Audit and run logs that don't bloat Postgres** — daily partitions
  archive to BigQuery automatically.

## What to read next

- The full data architecture — [`data-architecture/`](../data-architecture/)
- ADR-0001 (tiered storage) — [`infrastructure/architecture-decisions/adr-0001-tiered-storage.md`](../infrastructure/architecture-decisions/adr-0001-tiered-storage.md)
- The Cloud SQL Terraform module — [`infrastructure/terraform-modules/cloud-sql/`](../infrastructure/terraform-modules/cloud-sql/main.tf)
