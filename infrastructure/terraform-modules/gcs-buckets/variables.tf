###############################################################################
# gcs-buckets · variables
#
# The five capability-aligned GCS buckets per env (ADR-0035, architecture §10):
#   mh-governance-<env>  mh-corpus-<env>  mh-runtime-<env>
#   mh-logging-<env>     mh-external-<env>
###############################################################################

variable "project_id" {
  description = "GCP project that owns the buckets."
  type        = string
}

variable "location" {
  description = "Bucket location. us-central1 to co-locate with the data tier."
  type        = string
  default     = "us-central1"
}

variable "environment" {
  description = "Environment tag (dev|stage|prod) — the <env> suffix in each bucket name."
  type        = string
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment must be dev, stage, or prod."
  }
}

variable "storage_class" {
  description = "Default storage class for all five buckets. STANDARD per env-sizing-matrix.md §5."
  type        = string
  default     = "STANDARD"
}

variable "versioning_enabled" {
  description = "Object versioning for operational recovery (architecture §10 — versioning on)."
  type        = bool
  default     = true
}

variable "noncurrent_version_age_days" {
  description = "Lifecycle: delete noncurrent object versions older than this. Tiered retention per REF_storage_and_data_landscape.md."
  type        = number
  default     = 90
}

variable "force_destroy" {
  description = "Allow `terraform destroy` to delete a non-empty bucket. false everywhere — fail loud on a destroy with objects present."
  type        = bool
  default     = false
}

variable "labels" {
  description = "Caller labels merged with the module's standing label set."
  type        = map(string)
  default     = {}
}
