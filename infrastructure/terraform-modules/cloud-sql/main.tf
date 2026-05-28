###############################################################################
# cloud-sql · main
#
# One PostgreSQL 17 Enterprise instance per env (architecture §10):
#   - private IP only, peered over the network module's PSA range
#   - IAM database authentication ON  (cloudsql.iam_authentication flag)
#   - pgvector available as the `vector` extension (CREATE EXTENSION by the
#     migrator DDL — there is no Cloud SQL instance flag for it)
#   - deletion protection ON in every env, including dev
#   - eight logical databases + four roles
#
# DDL is NOT applied here. The migrator Cloud Run job (cloud-run-job module,
# INF-5) applies db/sql/000-004 against the databases. Terraform never runs
# psql; runtime services never migrate.
#
# Pure source — no provider block.
###############################################################################

locals {
  default_labels = {
    managed-by  = "terraform"
    capability  = "infrastructure"
    environment = var.environment
    component   = "cloud-sql"
  }
  labels = merge(local.default_labels, var.labels)

  # The four roles from cloud-sql-database-architecture / architecture §10.
  # mh_api_runtime + mh_api_migrator are NOLOGIN group roles; mh_api +
  # mh_migrator are LOGIN roles that map to IAM service accounts. The role
  # GRANT graph (who is a member of what, BYPASSRLS on mh_api_migrator) is
  # applied by the migrator DDL (db/sql/000-...), not here — Terraform's
  # google_sql_user only creates the login principals.
}

# --------------------------------------------------------------------------- #
# Instance
# --------------------------------------------------------------------------- #

resource "google_sql_database_instance" "this" {
  project          = var.project_id
  name             = var.instance_name
  region           = var.region
  database_version = var.database_version

  # Deletion protection is enforced at two layers: the GCP-side instance flag
  # (deletion_protection_enabled) AND the Terraform-side meta-argument
  # (deletion_protection). Both ON in every env — free, per architecture §8.
  deletion_protection = var.deletion_protection

  settings {
    edition           = var.edition
    tier              = var.tier
    availability_type = var.availability_type
    activation_policy = var.activation_policy
    disk_type         = "PD_SSD"
    disk_size         = var.disk_size_gb
    disk_autoresize   = true

    deletion_protection_enabled = var.deletion_protection

    ip_configuration {
      # Private IP only — no public IP, ever (architecture §10).
      ipv4_enabled                                  = false
      private_network                               = var.network_id
      enable_private_path_for_google_cloud_services = true
      ssl_mode                                      = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      start_time                     = "07:00" # UTC; aligns with the Redis maintenance hour
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = var.pitr_log_days
      backup_retention_settings {
        retained_backups = var.backup_retention_days
        retention_unit   = "COUNT"
      }
    }

    maintenance_window {
      day          = 7 # Sunday
      hour         = 7 # 07:00 UTC
      update_track = "stable"
    }

    # cloudsql.iam_authentication — enables IAM database auth so the two login
    # roles map to service accounts with no password on the runtime path.
    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }

    user_labels = local.labels
  }

  # The private-IP peering must exist before the instance is created.
  depends_on = [var.private_services_connection]

  lifecycle {
    # Surface every drift in plan. The one field Google mutates outside
    # Terraform is the maintenance version string (a top-level instance
    # attribute); ignore it so a routine patch does not churn the plan.
    ignore_changes = [maintenance_version]
  }
}

# --------------------------------------------------------------------------- #
# Logical databases — the eight from architecture §10
# --------------------------------------------------------------------------- #

resource "google_sql_database" "this" {
  for_each = toset(var.databases)

  project  = var.project_id
  name     = each.value
  instance = google_sql_database_instance.this.name

  # Default UTF8 / collation. The migrator DDL owns schema; this resource
  # only creates the empty database.
}

# --------------------------------------------------------------------------- #
# IAM database users — the two login roles mapped to service accounts
#
# google_sql_user with type CLOUD_IAM_SERVICE_ACCOUNT creates a Postgres role
# whose name is the SA email; Cloud SQL IAM auth then lets that SA connect
# with a short-lived token instead of a password. The NOLOGIN group roles
# (mh_api_runtime, mh_api_migrator) and the GRANT graph are created by the
# migrator DDL, not here.
# --------------------------------------------------------------------------- #

resource "google_sql_user" "iam" {
  for_each = toset(var.iam_database_users)

  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = trimsuffix(each.value, ".gserviceaccount.com")
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"
}
