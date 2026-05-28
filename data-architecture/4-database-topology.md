# Cloud SQL — four-database topology

> Excerpt from the canonical Mad Hare data architecture doc.

**Scope.** Mad Hare runs on one Cloud SQL Postgres 17 Enterprise instance
with **four logical databases** in production plus their `_dev`
rehearsal mirrors. Companion analytical/archival tier in BigQuery; raw
artifacts and document bodies in GCS.

## Fixed decisions

- One Cloud SQL for PostgreSQL 17 (Enterprise edition) instance replaces
  the prior AlloyDB cluster.
- **Tiered storage:** Cloud SQL is hot/transactional, BigQuery is
  analytical/archival, GCS is raw artifacts/published content.
- GCS is the object store for media, bundle payloads, large artifact
  bodies, **and document content** (Postgres holds nav, metadata, version
  control).
- `mh-api` is the only runtime service with direct relational access.
- Tenancy is **row-level via `tenant_id` + Row Level Security from day
  one**. Schema-per-tenant and database-per-tenant remain available paths
  without a data migration.
- `project_id` is the scope below `tenant_id` for run-level data.
  Canonical registry: `mh_app.public.projects` (tenant-scoped). Conflux
  agents work on projects but do not own them.
- Embeddings for retrieval are **centralized in `mh_conflux.corpus`** and
  mirrored from the content databases via the change-control pipeline.
- Run logs split into two tables: mutable `runtime.runs` summary kept
  forever in Postgres; immutable `runtime.run_log_events` (partitioned
  daily, 7-day hot window) archived to BigQuery `mh_conflux_run_logs.events`.
- Audit tables partitioned + archived to BigQuery (`mh_app_audit`,
  `mh_docs_audit`, `mh_sites_audit`, `mh_conflux_audit`).

## Target logical-database set

| Database | Env | Role |
|---|---|---|
| `mh_app` | prod | users, tenants, sessions, api keys, subscriptions, feature flags, app-level audit |
| `mh_app_dev` | dev | rehearsal mirror of `mh_app` |
| `mh_docs` | prod | documentation CMS (multi-tenant); powers public docs site + Conflux reference reads |
| `mh_docs_dev` | dev | rehearsal mirror of `mh_docs` |
| `mh_sites` | prod | headless sites CMS (multi-tenant); marketing + product + managed-site content |
| `mh_sites_dev` | dev | rehearsal mirror of `mh_sites` |
| `mh_conflux` | prod | agent runtime + registry + bundles + evals + audit + corpus (centralized vector store) |
| `mh_conflux_dev` | dev | rehearsal mirror of `mh_conflux` |

## Schema layout per database

### `mh_app`

| Schema | Purpose |
|---|---|
| `public` | `tenants` (canonical tenant registry), `projects` (tenant-scoped project registry) |
| `auth` | users, identities (OAuth/SSO), sessions, api_keys, tenant_members |
| `billing` | plans, subscriptions, usage_events |
| `app` | feature_flags, feature_flag_overrides |
| `audit` | events (platform audit log, partitioned daily, archived to BigQuery) |

### `mh_docs`

Document **bodies live in GCS**; Postgres holds nav, metadata, and
version-control records. `document_versions` carries
`storage_bucket` + `storage_key` + `content_hash` pointing at the GCS
object. An optional inline `excerpt` (≤1KB) supports listings.

| Schema | Purpose |
|---|---|
| `content` | documents, document_versions (immutable, GCS-backed bodies), document_sections, collections, collection_items, cross_references |
| `taxonomy` | taxonomies, terms, assignments |
| `media` | assets (GCS refs), references (usage tracking) |
| `workflow` | review_assignments (lightweight review) |
| `audit` | events (partitioned daily, drives corpus mirror, archived to BigQuery `mh_docs_audit`) |

### `mh_sites`

| Schema | Purpose |
|---|---|
| `content` | sites, locales, pages, page_versions, page_blocks |
| `nav` | navigations, redirects |
| `media` | assets, references |
| `forms` | forms, submissions |
| `seo` | metadata (per-entity SEO/OpenGraph/JSON-LD) |
| `analytics` | sessions, events (first-party stub; recommend external provider for primary) |
| `audit` | events (drives corpus mirror) |

### `mh_conflux`

| Schema | Purpose |
|---|---|
| `runtime` | `runs` (mutable summary, kept forever), `run_log_events` (immutable, daily-partitioned, 7-day hot window, archived to BigQuery), `run_state_snapshots` (checkpoints, separate from log archive) |
| `bundles` | bundles, bundle_members |
| `artifacts` | artifacts, artifact_versions, relationships |
| `registry` | registry_entries (denormalized lookup index) |
| `agents` | agent_definitions, agent_instructions, delegations |
| `evals` | datasets, scenarios, eval_runs, results, metrics |
| `corpus` | documents, document_chunks, document_embeddings (pgvector 1536d HNSW), mirror_jobs |
| `audit` | receipts, access_events, change_events (partitioned daily + archived), idempotency_keys (expires_at-driven cleanup) |

## Role model

| Role | Login | BYPASSRLS | Purpose |
|---|---|---|---|
| `mh_api_runtime` | no (group) | no | runtime DML; per-request tenant context required |
| `mh_api_migrator` | no (group) | yes | DDL, grants, bulk migration |
| `mh_api` | yes | no | login role used by `mh-api`; inherits `mh_api_runtime` |
| `mh_migrator` | yes | yes | login role used by migration tooling; inherits `mh_api_migrator` |

Cloud SQL IAM auth attaches to the LOGIN roles (`mh_api`, `mh_migrator`).
Application code never runs as the BYPASSRLS roles for normal request
handling.

## Extension baseline

| Database | Extensions |
|---|---|
| `mh_app` | `pgcrypto`, `citext` |
| `mh_docs` | `pgcrypto`, `citext`, `pg_trgm` |
| `mh_sites` | `pgcrypto`, `citext`, `pg_trgm` |
| `mh_conflux` | `pgcrypto`, `citext`, `pg_trgm`, `vector` (pgvector) |

Default embedding dimension is **1536** to match `text-embedding-3-large`.

## Future paths preserved

- **Per-client schemas.** When a client wants logical separation, create
  schemas inside `mh_docs` / `mh_sites` like `tenant_acme.documents` and
  repoint queries by tenant. `tenant_id` row-level remains as the safety
  net.
- **Per-client instances.** When a client needs hard isolation
  (regulatory/contractual), provision a separate Cloud SQL instance
  running the same DDL bundle. Identical schema; tenant-1 there is the
  only tenant.
- **Read replicas.** Cloud SQL supports them at the instance level.
  Docs/sites read traffic can be served from replicas without DDL
  changes.
- **New content databases.** E.g. `mh_dataroom`, `mh_email` — add them
  under the same pattern (multi-tenant + corpus-mirror-on-publish)
  without rearranging existing schemas.
