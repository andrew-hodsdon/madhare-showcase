# ADR-0001 — Cloud SQL + BigQuery + GCS tiered storage

> Excerpt from the canonical Mad Hare ADR set. Trimmed for showcase use;
> the live ADR includes additional supersession links to prior internal
> ADRs and the run-log invariants in their full operational form.

**Status:** Accepted. Supersedes the prior AlloyDB-centric posture.
**Date:** 2026-05-14.

## Core decision

Migrate off AlloyDB to **Cloud SQL for PostgreSQL (Enterprise edition) +
pgvector**. Adopt a tiered architecture:

- **Cloud SQL** — hot transactional source of truth, low-latency.
- **BigQuery** — analytical / archival, append-heavy logs and large
  datasets.
- **GCS** — raw artifacts, published docs, export targets.

### Rationale

- The prior AlloyDB instance used none of AlloyDB's differentiators
  (columnar engine, ScaNN, read pools, HA). It was vanilla OLTP paying a
  premium.
- Four of five data domains are pure OLTP or object storage — zero
  AlloyDB benefit.
- Cloud SQL Enterprise is ~35–60% cheaper on compute for identical
  workloads.
- A purpose-built AlloyDB cluster is the planned end-state once the
  flagship retrieval-heavy workload goes live (steady, large, RRF over
  millions of embeddings — a legitimate AlloyDB case). That cluster will
  be built fresh and benchmark-sized; the current instance is not a seed
  of it. Keeping AlloyDB now = paying end-state infrastructure economics
  during a pre-revenue phase.
- The Postgres → AlloyDB migration path is clean: schema, embedding
  pipeline, and RRF query logic port directly. Nothing built now is
  throwaway.

## Storage tiers

| Tier | Service | Role |
|---|---|---|
| Hot | Cloud SQL (Postgres) | Transactional source of truth; low-latency |
| Analytical | BigQuery | Append-heavy logs, large datasets, bursty analytical queries; serverless, pay-per-scan |
| Object | Google Cloud Storage | Raw artifacts, published docs, export targets |

**Principle:** BigQuery is **ADDITIVE** to Postgres, never a replacement
for the hot path. Never put login/account/form-submission traffic in
BigQuery.

## Data placement

| Domain | Home |
|---|---|
| AI audit / agent run logs | Postgres (hot window) → BigQuery (archive) |
| Agent corpus — runtime RAG | GCS (artifacts) + Postgres/pgvector (embeddings + metadata) |
| Site documentation | GCS (content) + Postgres (nav structure, metadata, versions) |
| Web content, form submissions | Postgres |
| Users, accounts, config, dashboards | Postgres |
| Fine-tuning corpus (future) | Export from BigQuery → GCS as JSONL, on demand |

## Run logs — detailed design

Two distinct tables, two disciplines:

1. `run_log_events` — **IMMUTABLE event stream**. INSERT only. Never
   UPDATE or DELETE individual rows. Each agent handoff / context update
   / tool call / error is a new event row.
2. `runs` — **MUTABLE run summary** (status, timing, outcome). Small,
   stays in Postgres permanently, NOT archived. This is the only table
   that gets updated.

Hot window: events live in Postgres for a **7-day window** (start at 7;
widen based on real query patterns). After the window, the day's
partition is archived to BigQuery and dropped from Postgres. The data is
not "moved on a timer" — the window defines where the authoritative copy
lives while access is interactive.

Live UI (streaming run state during execution) reads ONLY from the
Postgres hot tier — index-only reads on `(run_id, seq)`, polled or via
LISTEN/NOTIFY.

### Postgres DDL — hot tier

```sql
CREATE TABLE runtime.run_log_events (
    event_id      uuid        DEFAULT gen_random_uuid(),
    run_id        uuid        NOT NULL,
    tenant_id     uuid        NOT NULL,
    project_id    uuid        NOT NULL,
    seq           bigint      NOT NULL,
    agent_name    text        NOT NULL,
    event_type    text        NOT NULL,
    payload       jsonb       NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (created_at, run_id, seq)
) PARTITION BY RANGE (created_at);

CREATE INDEX ON runtime.run_log_events (run_id, seq);
CREATE INDEX ON runtime.run_log_events (project_id, created_at);
```

Daily partitions; eviction = `DROP PARTITION`, never `DELETE`.

### BigQuery DDL — archive

```sql
CREATE TABLE mh_conflux_run_logs.events (
    event_id    STRING,
    run_id      STRING,
    tenant_id   STRING,
    project_id  STRING,
    seq         INT64,
    agent_name  STRING,
    event_type  STRING,
    payload     JSON,
    created_at  TIMESTAMP
)
PARTITION BY DATE(created_at)
CLUSTER BY tenant_id, project_id, agent_name;
```

Clustering is the cost lever: queries filtering on clustered columns
prune scanned bytes.

### Archive job

- Schedule: nightly (Cloud Scheduler → Cloud Run job).
- Select the closed-out (previous day) Postgres partition.
- **BATCH LOAD** to BigQuery — never streaming inserts.
- Verify row count landed in BigQuery matches source partition.
- Only then DROP the Postgres partition older than the hot window.
- Idempotent and safe because events are append-only.

### Invariants (do not violate)

- `run_log_events`: INSERT only.
- Never modify or backfill a closed BigQuery partition — this preserves
  automatic aging into long-term (~50% cheaper) storage.
- Archive = **copy → verify → drop**. Never drop before verify.
- Batch load, not streaming, for archival.

## Open questions — revisit with real data

- **Hot window length:** start at 7 days. Instrument how often queries
  hit past the window. If frequent: widen to 30 days, add BI Engine
  reservation for the log dataset, or keep permanent downsampled
  per-run/per-agent aggregates in Postgres and reserve BigQuery for full
  event-level forensics.
- **AlloyDB trigger for the corpus path:** revisit when runtime RAG
  outgrows pgvector (tens of millions of embeddings, high QPS, p99
  latency caching can't rescue). AlloyDB should be a chosen answer, not
  a default.
