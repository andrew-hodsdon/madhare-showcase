# GCP Infrastructure — Architecture Overview

Condensed from the platform's full architecture document. Five sections.

## 1. Locked decisions

These are settled — they're inputs to every decision below.

| # | Decision |
|---|---|
| L1 | **Single GCP org, parallel folder tree.** No org migration; a `madhare` folder lives next to the existing tree. |
| L2 | **Three environments** — `dev`, `stage`, `prod`. Terraform parameterized per env. |
| L3 | **Asymmetric sizing.** `prod` always-on and large; `dev`/`stage` small and default-OFF (run during deploy/test windows only). |
| L4 | **VPC yes; no global LB in `dev`.** Dev is reached via `*.run.app` URLs / Cloud Run domain mappings. |
| L5 | **Self-hosted Redis** on a ~$7/mo `e2-micro` Compute VM — not Memorystore. |
| L6 | **Migrator DDL is snapshotted into the repo at `db/sql/`.** A container image cannot bake in what's not in the repo. |
| L7 | **Terraform applies via Infrastructure Manager** — not Cloud Build, not from a laptop. |
| L8 | **$500/mo cost cap** until real-data workload arrives. Apply-staging resolves the prod-always-on tension. |
| L9 | **Auth gate.** No mutating surface reaches a deployed environment without a real auth posture. |
| L10 | **Cloud SQL PG17 Enterprise.** Never AlloyDB. Never Enterprise Plus (except prod with CUD). |
| L11 | **Documentation-as-code.** Repo authors; Cloud SQL is the ingested runtime authority. |

## 2. Projects and folders

```
hareconflux.dev (org)
└── folders/madhare/
    ├── madhare-tf-bootstrap   ← state buckets, deploy SAs (one-time apply)
    ├── madhare-shared-net     ← VPC, DNS zones, Artifact Registry
    ├── madhare-dev            ← all workloads + data for dev
    ├── madhare-stage          ← designed in TF; not applied
    └── madhare-prod           ← designed in TF; not applied
```

The shared-net project hosts the VPC and DNS so dev/stage/prod can attach
to the same network topology without paying for triplicate VPCs. Identity
Platform tenants are per-env (one tenant per env, in that env's project).

## 3. Network

One VPC per env. Single regional subnet (`us-central1`). Two reserved
secondary ranges for a future GKE deployment (cheaper to reserve now than
to rebuild the VPC later). One private services access range for Cloud
SQL peering (a `/24` carved away from the workload subnet).

- **No public IP** on any workload. Cloud Run uses Direct VPC egress.
- **Cloud NAT** carries egress for private-IP-only resources. ~$32/mo
  fixed cost when allocated — destroyed when dev is off.
- **IAP-only SSH.** The only firewall rule that allows port 22 is from
  the IAP TCP forwarding source range (`35.235.240.0/20`). No public SSH.

## 4. Data tier

(Covered in detail in [ADR-0001](./architecture-decisions/adr-0001-tiered-storage.md))

- **Cloud SQL Postgres 17 Enterprise**, one instance per env, private IP,
  IAM database authentication, deletion protection ON, 8 logical
  databases (`mh_app`, `mh_docs`, `mh_sites`, `mh_conflux` + `_dev`
  rehearsal mirrors). Default-OFF in `dev` — `activation_policy =
  "NEVER"` bills storage only when stopped.
- **Five capability-aligned GCS buckets per env** (ADR-0035) — same
  prefix grammar in every bucket.
- **BigQuery datasets** — one for archived run logs, one per
  audit-emitting database, one for operational logs (sink target).

## 5. Identity and access

- **Service-account impersonation pattern.** All infra ops impersonate a
  deploy SA. Human ADC is only used for the first bootstrap apply. No
  standing user IAM bindings on mutating resources.
- **Workspace groups as roles.** Membership in a Workspace group confers
  baseline-read access; elevation happens through PAM.
- **PAM for time-boxed elevation.** Each entitlement has an eligible
  group, max duration, optional justification regex, an approval workflow
  (zero, one, or two steps), and the IAM bindings the grant confers.
- **PAM approver agent.** A service-account that votes on PAM requests
  according to policy. It can approve, but an org-scope IAM Deny policy
  prevents it from mutating IAM, authoring custom roles, or removing the
  Deny policy itself.

## 6. CI / CD

Three explicit surfaces, three responsibilities:

| Surface | Owns |
|---|---|
| **Infrastructure Manager** | `terraform apply` against env projects. Plans reviewed before apply. |
| **Cloud Build** | Builds container images (mh-api, web apps, migrator). Pushes to Artifact Registry. |
| **GitHub Action (PR-gate)** | Ingests `canonical/` corpus into Cloud SQL on merge. |
