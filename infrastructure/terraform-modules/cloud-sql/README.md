# cloud-sql · Terraform module

One **Cloud SQL Postgres 17 Enterprise** instance per environment.

## Posture

- **Private IP only.** `ipv4_enabled = false`; the instance attaches via
  the private services access (PSA) peering range from the `network`
  module. No public IP, ever.
- **IAM database authentication.** The `cloudsql.iam_authentication` flag
  is `on`. The two login roles (`mh_api`, `mh_migrator`) are created as
  `CLOUD_IAM_SERVICE_ACCOUNT` users — Postgres role names are the SA
  emails; Cloud SQL exchanges the SA's OAuth token for a short-lived
  database token. No passwords on the runtime path.
- **Deletion protection ON in every env, including dev.** Enforced at
  both layers (the GCP-side `deletion_protection_enabled` instance flag
  and the Terraform-side `deletion_protection` meta-argument). It's free.
- **`pgvector` available** as the `vector` extension. `CREATE EXTENSION`
  is issued by the migrator DDL — no Cloud SQL flag for it.
- **Eight logical databases** by default — the four prod-named DBs plus
  their `_dev` rehearsal mirrors.
- **Daily backups + PITR.** 7 backups retained, 1 day of WAL retention in
  dev (sizing knobs).

## Scope boundary

This module provisions the **instance + databases + IAM-mapped roles**.
It does **not** apply DDL — that's the migrator Cloud Run job. Terraform
never runs `psql`; runtime services never run migrations.

## Inputs worth pointing at

| Variable | Default | Notes |
|---|---|---|
| `database_version` | `POSTGRES_17` | Validated regex; allows `17–19` future-forward |
| `edition` | `ENTERPRISE` | Or `ENTERPRISE_PLUS` for prod with CUD |
| `tier` | `db-g1-small` | The smallest viable tier — dev sizing |
| `availability_type` | `ZONAL` | `REGIONAL` for prod HA |
| `activation_policy` | `NEVER` | Default-OFF in dev; storage-only billing when stopped |
| `deletion_protection` | `true` | Belt + suspenders |

The full inputs are in `variables.tf`; the env composition passes the
sizing from `env-sizing-matrix.md`.

## How the env composition uses it

See [`../../env-composition-excerpt.tf`](../../env-composition-excerpt.tf)
for the data-tier excerpt:

```hcl
module "cloud_sql" {
  source = "../../modules/cloud-sql"

  project_id  = local.project_id
  region      = var.region
  environment = var.environment

  instance_name         = "mh-conflux-platform-${var.environment}"
  tier                  = var.cloudsql_tier
  disk_size_gb          = var.cloudsql_disk_size_gb
  availability_type     = var.cloudsql_availability_type
  activation_policy     = var.cloudsql_activation_policy
  deletion_protection   = true

  network_id                  = module.network.network_id
  private_services_connection = module.network.private_services_connection

  iam_database_users = [
    module.iam.service_account_emails["mh-api"],
    module.iam.service_account_emails["mh-migrator"],
    module.iam.service_account_emails["mh-conflux"],
  ]

  labels = local.common_labels
}
```

## See also

- [ADR-0001 — Tiered storage](../../architecture-decisions/adr-0001-tiered-storage.md)
- [Data architecture — 4-database topology](../../../data-architecture/4-database-topology.md)
