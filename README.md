# Mad Hare Platform — Showcase

A curated set of excerpts from the **Mad Hare platform**, a GCP-native
multi-tenant system I'm building from the ground up. The full platform is
private; this repository is a portfolio surface, intended to give clients and
collaborators a concrete look at how I design and ship production
infrastructure, data, and application code.

Andrew Hodsdon · 2026

---

## What you're looking at

Mad Hare is a monorepo platform that hosts:

- **Conflux** — an agent-runtime + retrieval product
- A **headless CMS plane** (`mh_docs`, `mh_sites`) backing a public docs site
  and customer marketing surfaces
- An **operator/admin plane** that stewards every tenant from one place
- A **schema-driven web runtime** that lets multiple tenant sites share one
  component contract

The platform is built greenfield on GCP — single GCP organization, three
environments, IaC end-to-end. This package shows representative slices from
each pillar.

## The four pillars

| Pillar | What it shows | Where to start |
|---|---|---|
| **Infrastructure** | GCP Terraform — Cloud SQL Postgres 17 Enterprise, five capability-aligned GCS buckets, VPC with private services access, IAM Deny policies, PAM entitlements, log sinks | [`infrastructure/`](./infrastructure/) |
| **Data architecture** | Tiered storage (Cloud SQL hot + BigQuery analytical + GCS object), four-database topology with row-level tenancy, pgvector-backed corpus mirror | [`data-architecture/`](./data-architecture/) |
| **API** | NestJS contract-driven controllers, agent OIDC auth, per-request tenant propagation into Postgres RLS, single error envelope, OpenAPI generation | [`api/`](./api/) |
| **Web app** | Next.js admin shell with server-side session gate, schema-driven page composition (one component contract → many tenant sites) | [`web/`](./web/) |

If you only have ten minutes, read the **four case studies** in
[`case-studies/`](./case-studies/) — each one walks through a real decision
from the platform with the constraints and tradeoffs.

## The case studies

1. [Greenfield GCP — single org, three envs, $500/mo cost cap](./case-studies/01-greenfield-gcp.md)
2. [Tiered data architecture — why Cloud SQL + BigQuery + GCS](./case-studies/02-tiered-data-architecture.md)
3. [Agent platform — Conflux, OIDC, dispatch, run logs](./case-studies/03-agent-platform.md)
4. [Schema-driven frontend — one component contract, many sites](./case-studies/04-schema-driven-frontend.md)

## What's deliberately not here

- **No tfstate, no secrets, no tfvars** — only `.example` and module sources.
- **No runtime configuration** — `.env`, billing account IDs, JWKS endpoints,
  Identity Platform tenant IDs are all redacted or omitted.
- **No proprietary client code** — this is platform-side only.
- **No build harness** — these excerpts are read-only; they will not compile
  in isolation. They reference internal `@mh/types/*` and
  `@madhare/web-auth/*` packages that aren't in this repo. The goal is
  evaluation, not bootstrapping a copy.

The shape of each module, the comment density, the contract-first patterns,
and the architectural decisions are all the real thing.

## License

[All rights reserved](./LICENSE.md). This repository is published for
evaluation. The code is not licensed for reuse, redistribution, or derivative
work. If you're a prospective client and want to discuss a similar build,
[get in touch](./ABOUT.md).

## About

[Who I am, what I work on, how to reach me.](./ABOUT.md)
