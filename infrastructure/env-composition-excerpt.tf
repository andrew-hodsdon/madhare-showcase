###############################################################################
# Mad Hare — dev env composition · data-tier excerpt
#
# This is the data-tier portion of the dev environment composition. It pulls
# the cloud-sql, gcs-buckets, and bigquery modules together and wires bucket
# IAM for the runtime service accounts.
#
# The full env composition has ~16 .tf files: data-tier (this), network,
# cloud-run, edge, iam, identity, secrets, etc. Stage and prod are designed
# in Terraform but their `terraform apply` is gated behind a client
# engagement (apply-staging). All values come from variables.tf so prod
# sizing is a tfvars change, never a re-architecture.
#
# Cross-reference: architecture-overview.md §4, ADR-0001, ADR-0035.
###############################################################################

# --- Cloud SQL --------------------------------------------------------------
# PG17 Enterprise, private IP, IAM auth, deletion protection, default-OFF.
# The two login roles (mh_api, mh_migrator) are mapped to their service
# accounts as IAM database users. DDL is applied by the migrator job, not here.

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
  backup_retention_days = var.cloudsql_backup_retention_days
  pitr_log_days         = var.cloudsql_pitr_log_days
  deletion_protection   = true

  network_id                  = module.network.network_id
  private_services_connection = module.network.private_services_connection

  # The eight logical databases come from the module default. The IAM
  # database users are the mh-api, mh-migrator, and mh-conflux runtime SAs.
  # mh-conflux (the Conflux dispatch service) needs an IAM database role
  # so it can connect to mh_conflux and mh_app; the migrator bootstrap
  # grants it into mh_api_runtime.
  iam_database_users = [
    module.iam.service_account_emails["mh-api"],
    module.iam.service_account_emails["mh-migrator"],
    module.iam.service_account_emails["mh-conflux"],
  ]

  labels = local.common_labels
}

# --- GCS — the five capability-aligned buckets ------------------------------

module "gcs_buckets" {
  source = "../../modules/gcs-buckets"

  project_id  = local.project_id
  location    = var.region
  environment = var.environment

  labels = local.common_labels
}

# Bucket-scoped object access for the runtime SAs. mh-api reads/writes
# document bodies + corpus; the corpus mirror writes the corpus bucket.
# Kept next to the bucket (not in the iam module) so bucket IAM travels with
# the bucket.
resource "google_storage_bucket_iam_member" "mh_api_governance" {
  bucket = module.gcs_buckets.bucket_names["governance"]
  role   = "roles/storage.objectAdmin"
  member = module.iam.service_account_member_strings["mh-api"]
}

resource "google_storage_bucket_iam_member" "mh_api_corpus" {
  bucket = module.gcs_buckets.bucket_names["corpus"]
  role   = "roles/storage.objectViewer"
  member = module.iam.service_account_member_strings["mh-api"]
}

resource "google_storage_bucket_iam_member" "mh_api_runtime" {
  bucket = module.gcs_buckets.bucket_names["runtime"]
  role   = "roles/storage.objectAdmin"
  member = module.iam.service_account_member_strings["mh-api"]
}

resource "google_storage_bucket_iam_member" "corpus_mirror_corpus" {
  bucket = module.gcs_buckets.bucket_names["corpus"]
  role   = "roles/storage.objectAdmin"
  member = module.iam.service_account_member_strings["mh-corpus-mirror"]
}

resource "google_storage_bucket_iam_member" "archive_worker_logging" {
  bucket = module.gcs_buckets.bucket_names["logging"]
  role   = "roles/storage.objectAdmin"
  member = module.iam.service_account_member_strings["mh-archive-worker"]
}

# mh-migrator reads seed dumps from the runtime bucket (mh-seeder job).
# Write access is not granted — the migrator only reads dumps uploaded
# from outside (e.g. by an operator via gsutil/gcloud storage).
resource "google_storage_bucket_iam_member" "migrator_runtime_reader" {
  bucket = module.gcs_buckets.bucket_names["runtime"]
  role   = "roles/storage.objectViewer"
  member = module.iam.service_account_member_strings["mh-migrator"]
}

# --- BigQuery — the six datasets --------------------------------------------

module "bigquery" {
  source = "../../modules/bigquery"

  project_id  = local.project_id
  location    = var.region
  environment = var.environment

  labels = local.common_labels
}
