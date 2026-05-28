# Infrastructure

Mad Hare's GCP footprint, in Terraform. Three environments (`dev`, `stage`,
`prod`), a shared host project for VPC + DNS + Artifact Registry, and a
bootstrap project that holds remote state and the deploy service accounts.

## What's here

| Path | What it is |
|---|---|
| [`architecture-overview.md`](./architecture-overview.md) | Condensed read of the architecture — five sections, decisions in context |
| [`architecture-decisions/`](./architecture-decisions/) | The two load-bearing ADRs (tiered storage; URI namespace + bucket scheme) |
| [`terraform-modules/`](./terraform-modules/) | Six modules — the most representative slice of the platform |
| [`env-composition-excerpt.tf`](./env-composition-excerpt.tf) | How the env composition pulls the modules together (data tier excerpt) |

## The modules

| Module | What it owns |
|---|---|
| [`cloud-sql/`](./terraform-modules/cloud-sql/) | One PG17 Enterprise instance — private IP, IAM auth, deletion protection, 8 logical DBs, 2 IAM-mapped login roles |
| [`gcs-buckets/`](./terraform-modules/gcs-buckets/) | The five capability-aligned buckets per env (ADR-0035) |
| [`network/`](./terraform-modules/network/) | One per-env VPC — single regional subnet, private services access for Cloud SQL peering, Cloud NAT for egress, IAP-only SSH |
| [`deny-policy/`](./terraform-modules/deny-policy/) | Org-scope IAM Deny policy that blocks the PAM approver agent from every self-escalation path |
| [`pam-entitlements/`](./terraform-modules/pam-entitlements/) | PAM entitlement catalog — eligible group, max duration, justification, approval workflow, role bindings |
| [`log-sinks/`](./terraform-modules/log-sinks/) | Cloud Logging sinks routing the operational log track to BigQuery |

Three more modules — DNS, Artifact Registry, Secret Manager — exist in the
real platform but are routine wiring and are omitted from this excerpt.

## How to read a module

Each module folder has:

- `main.tf` — resources
- `variables.tf` — typed inputs with validation
- `outputs.tf` — what callers consume
- `README.md` — what the module is for and how the env composition uses it

Modules are **pure source** — no provider block. The env root wires
providers and passes them in. This is the canonical Terraform module
shape and lets the same module run against different projects without
fork/copy.

## Patterns worth pointing at

- **Capability labels.** Every resource carries
  `capability = "<one-of-seven>"` so cost and access reporting attribute
  the resource to the team that owns its data. The seven capabilities
  (platform-engineering, data-engineering, corpus-governance,
  infrastructure, agent-operations, product-surface, operator-experience)
  are an enum defined once and used everywhere — in URI namespaces, in
  bucket ownership, in service account names.
- **Sizing on the env composition, not the module.** Modules have safe
  dev-defaults (`tier = "db-g1-small"`, `availability_type = "ZONAL"`,
  `activation_policy = "NEVER"`). The env composition for `prod` passes
  larger values. The same module file produces a $1/day dev instance and
  a $230/month prod instance.
- **Deletion protection on everywhere.** It's free. Every Cloud SQL
  instance, including `dev`, has it on at both layers (the GCP-side flag
  and the Terraform meta-argument). A destroy that should never happen
  fails twice before it can take a database with it.
- **No public IP on data resources.** Cloud SQL has `ipv4_enabled =
  false` and joins via private services access. Egress from private-IP
  workloads goes through Cloud NAT — the only public IP in the whole VPC.
- **Sinks get unique writer identities.** Each `google_logging_project_sink`
  has `unique_writer_identity = true` and that identity is granted
  `dataEditor` on its destination BigQuery dataset. Least-privilege per
  sink, not a shared writer.

## What's deliberately not here

- **`tfstate`, `terraform.tfvars`, `tfplan`** — none of them.
- **The bootstrap stack** — the chicken-and-egg piece that creates the
  state buckets and the deploy SA. It's straightforward but reveals org
  topology I'd rather not.
- **`cloud-run.tf`, `iam.tf`, `identity.tf`** from the env composition.
  The data tier ([`env-composition-excerpt.tf`](./env-composition-excerpt.tf))
  is the most useful read.
