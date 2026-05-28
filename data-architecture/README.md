# Data architecture

How the platform's data is laid out across Cloud SQL, BigQuery, and GCS,
and how multi-tenancy and the corpus mirror work end-to-end.

## What's here

| File | What it covers |
|---|---|
| [`4-database-topology.md`](./4-database-topology.md) | The four logical databases on one Cloud SQL instance, per-database schema layout, role model, extension baseline |
| [`tenancy-and-rls.md`](./tenancy-and-rls.md) | Row-level tenancy from day one — RLS policies, the runtime vs migrator role split, request-time `SET LOCAL` propagation |
| [`corpus-mirror.md`](./corpus-mirror.md) | Centralized corpus in `mh_conflux.corpus`, provenance preservation, the audit-event-driven mirror worker |

## The principle

- **One Cloud SQL instance, four logical databases.** No second migration
  when a client needs hard isolation — provision a separate instance
  running the same DDL bundle.
- **BigQuery is additive.** It absorbs append-heavy, archival workloads
  (audit, run logs). It never replaces the hot transactional path.
- **Row-level tenancy from day one.** Every multi-tenant table has
  `tenant_id` + RLS. Schema-per-tenant and database-per-tenant remain
  available paths without a data migration.
- **One vector store.** The corpus lives in `mh_conflux.corpus`,
  mirrored from `mh_docs` and `mh_sites` by the audit-driven mirror
  worker. Agents query one place; provenance always points back to the
  source.

See also:

- [ADR-0001 — tiered storage](../infrastructure/architecture-decisions/adr-0001-tiered-storage.md)
- [Case study 2 — Tiered data architecture](../case-studies/02-tiered-data-architecture.md)
