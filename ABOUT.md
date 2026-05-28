# About

## Andrew Hodsdon

I'm a platform engineer based in the US, working across cloud
infrastructure, backend APIs, and frontend systems. I prefer end-to-end
ownership of small-to-medium platforms: the part where the same person owns
the Terraform that provisions the database, the migration that creates its
schema, the API that fronts it, and the UI that consumes the API.

Mad Hare — the platform this repository excerpts — is a system I'm
building greenfield to demonstrate exactly that posture. It's a
multi-tenant, GCP-native platform with:

- One Cloud SQL Postgres 17 Enterprise instance, four logical databases,
  row-level tenancy via Postgres RLS
- A pgvector-backed corpus that mirrors document publishes through a
  provenance-preserving pipeline
- An agent runtime (Conflux) that authenticates via Google OIDC service
  account tokens
- A schema-driven web runtime where multiple tenant sites share one
  component contract
- Hard cost discipline — designed for enterprise shape, sized for the
  pre-revenue runway it's currently in

I use modern AI tooling (Claude Code, agent-driven development) as a
multiplier — design, write, review, and ship at the pace this kind of
build needs. The repository you're reading was assembled with that tooling
under my direction, the same way I'd run a client engagement.

## What I'm looking for

- **GCP infrastructure work** — Terraform, IAM design, network topology,
  Cloud SQL/AlloyDB, BigQuery, identity governance.
- **Backend architecture** — multi-tenant SaaS APIs, contract-first
  patterns, agent-friendly platforms.
- **Greenfield platform builds** — the part where the right early
  decisions (auth posture, data placement, deployment model) make every
  later decision easier.

I work hourly, fixed-bid, or per-milestone — whichever fits the client.
Fluent in English, US time zones.

## How to reach me

- **Upwork**: search "Andrew Hodsdon" (profile linked from any inbound
  proposal)
- **Email**: provided on Upwork on request
- **LinkedIn**: provided on Upwork on request

For prospective client conversations, please open the conversation on
Upwork so the engagement starts on a known surface. For peer/collaborator
conversations, any of the above works.
