# Case Study 1 — Greenfield GCP: single org, three envs, $500/mo cap

## The problem

The Mad Hare platform needed a fresh GCP footprint. The prior infrastructure
had drifted (mixed AlloyDB usage, ad-hoc IAM bindings, no Infrastructure
Manager). I had three constraints in tension:

1. **Enterprise shape from day one.** Three environments (`dev`, `stage`,
   `prod`), one shared host project for network, IAM Deny policies on
   privileged service accounts, PAM entitlements for time-boxed elevation,
   no public ingress to data resources.
2. **A hard $500/month cost cap** until real client revenue lands.
3. **No surface reachable in a deployed environment without real auth.**

## The shape I designed

Four projects on the existing GCP org:

```
hareconflux.dev (org)
└── folders/madhare/
    ├── madhare-shared-net   ← VPC, DNS zones, Artifact Registry shared image store
    ├── madhare-dev          ← Cloud Run, Cloud SQL, GCS, BigQuery, Identity Platform
    ├── madhare-stage        ← (designed, not provisioned yet)
    └── madhare-prod         ← (designed, not provisioned yet)
```

**Asymmetric sizing.** `prod` is designed always-on and large; `dev` and
`stage` are small and default-OFF — `activation_policy = "NEVER"` on the
Cloud SQL instance, scale-to-zero on Cloud Run. The Postgres instance bills
storage only when stopped, which is the largest cost lever I have under the
$500 cap.

**Stage and prod are designed in Terraform but not applied.** The Terraform
authors the prod variables and module wiring; `terraform plan` validates
the shape. `terraform apply` is gated on a client engagement that justifies
the cost. This is the **apply-staging** pattern — design now, pay later.

## Decisions worth highlighting

### Documentation lives in the repo, not in Cloud SQL

A prior platform rule held that *all documentation lives in Cloud SQL and
docs do not live in repos at all*. That rule had no coherent authoring
story — Cloud SQL is a runtime store, not an authoring surface. It can't
be branched, diffed, or reviewed in a PR.

I backed it off into a precise model:

- **Authoring source of truth → the repo.** Branches, diffs, PR review, git
  history.
- **Runtime authority → Cloud SQL.** Chunked, embedded, revisioned,
  queryable — what Conflux and the docs site serve.
- **Projection → a PR-gate GitHub Action** that ingests on every merge.

Because ingestion is mandatory on merge, the database can never drift from
the repo — which was the fear behind the original "no docs in repos" rule.
The fear is addressed *and* there's a real authoring surface.

### Terraform apply via Infra Manager, not from a laptop

`terraform apply` runs in **GCP-managed Infrastructure Manager**, not
Cloud Build, not from anyone's laptop. Cloud Build builds container images;
Infra Manager owns apply; a dedicated GitHub Action owns docs ingestion.
Three CI surfaces, three explicit responsibilities.

### IAM Deny policies on the PAM approver SA

There's an agent in the platform that approves PAM elevation requests. That
agent must not be able to grant itself elevated permissions. I attach an
**organization-scope IAM Deny policy** to its service account that blocks
the specific permissions an attacker would chain to self-escalate:

```hcl
denied_permissions = [
  "iam.googleapis.com/serviceAccounts.create",
  "iam.googleapis.com/serviceAccounts.setIamPolicy",
  "iam.googleapis.com/roles.create",
  "resourcemanager.googleapis.com/projects.setIamPolicy",
  "resourcemanager.googleapis.com/organizations.setIamPolicy",
  "privilegedaccessmanager.googleapis.com/entitlements.create",
  "iam.googleapis.com/denypolicies.update",   # can't remove its own constraint
  ...
]
```

The Deny policy applies to a single principal — the agent SA — with no
exception principals. The full module is in
[`infrastructure/terraform-modules/deny-policy/`](../infrastructure/terraform-modules/deny-policy/main.tf).

### Service account impersonation, not user IAM

All infrastructure operations impersonate a deploy service account. The
only human IAM binding is the bootstrap apply that creates the deploy SA in
the first place. After bootstrap there are no standing user IAM bindings on
mutating resources — humans elevate through PAM (timeboxed, audited,
approved) for any privileged action.

## What this got us

- A Terraform footprint of ~1800 lines of HCL across 16 modules and the
  `dev` env composition.
- A reproducible bootstrap — `terraform apply` from a clean GCP project
  reproduces the entire `dev` env.
- Under the $500/mo cap with the data tier provisioned but stopped.
- A documented apply-staging path to `stage` and `prod` that's a `tfvars`
  change, never a re-architecture.

## What to read next

- The full GCS bucket design — [ADR-0035: capability-aligned buckets](../infrastructure/architecture-decisions/adr-0035-uri-namespace.md)
- The Terraform modules themselves — [`infrastructure/terraform-modules/`](../infrastructure/terraform-modules/)
- The env composition pattern — [`infrastructure/env-composition-excerpt.tf`](../infrastructure/env-composition-excerpt.tf)
