###############################################################################
# cloud-sql · variables
#
# Inputs for one PostgreSQL 17 Enterprise instance: private IP, IAM database
# authentication, deletion protection, eight logical databases, four roles.
# Sizing comes from env-sizing-matrix.md §2; the env root passes it through.
#
# Scope boundary: this module provisions the INSTANCE + DATABASES + ROLES.
# It does NOT apply DDL — that is the migrator Cloud Run job (INF-5), with the
# canonical DDL snapshotted to db/sql/. Terraform never runs psql.
###############################################################################

variable "project_id" {
  description = "GCP project that owns the Cloud SQL instance."
  type        = string
}

variable "region" {
  description = "GCP region for the instance. us-central1 in dev."
  type        = string
  default     = "us-central1"
}

variable "environment" {
  description = "Environment tag (dev|stage|prod)."
  type        = string
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment must be dev, stage, or prod."
  }
}

variable "instance_name" {
  description = "Cloud SQL instance name. Convention mh-conflux-platform-<env> per cloud-sql-database-architecture."
  type        = string
}

variable "database_version" {
  description = "PostgreSQL major version. Locked to POSTGRES_17 (architecture L10 — never AlloyDB, never Enterprise Plus)."
  type        = string
  default     = "POSTGRES_17"
  validation {
    condition     = can(regex("^POSTGRES_1[7-9]$", var.database_version))
    error_message = "database_version must be POSTGRES_17 or later."
  }
}

variable "edition" {
  description = <<-EOT
    Cloud SQL edition. Either ENTERPRISE (dev/stage default) or
    ENTERPRISE_PLUS (prod, with CUD). Prior architecture-L10 lock-to-
    ENTERPRISE relaxed 2026-05-26: prod runs ENTERPRISE_PLUS
    db-perf-optimized-N-2 under a committed-use discount (~$230/mo at
    32¢/hr); the data-cache + faster failover are worth the per-vCPU
    premium when the CUD makes it cheaper than the prior ENTERPRISE tier.
    Dev stays on ENTERPRISE (no CUD). See infra/design/env-sizing-matrix.md.
  EOT
  type        = string
  default     = "ENTERPRISE"
  validation {
    condition     = contains(["ENTERPRISE", "ENTERPRISE_PLUS"], var.edition)
    error_message = "edition must be ENTERPRISE or ENTERPRISE_PLUS."
  }
}

variable "tier" {
  description = "Machine tier. dev=db-g1-small (smallest viable); stage/prod scale up per env-sizing-matrix.md §2."
  type        = string
  default     = "db-g1-small"
}

variable "disk_size_gb" {
  description = "Initial SSD size in GB. dev=20; auto-grow is enabled so this is a floor."
  type        = number
  default     = 20
  validation {
    condition     = var.disk_size_gb >= 10
    error_message = "disk_size_gb must be at least 10."
  }
}

variable "availability_type" {
  description = "ZONAL (dev/stage) or REGIONAL (prod HA). env-sizing-matrix.md §2."
  type        = string
  default     = "ZONAL"
  validation {
    condition     = contains(["ZONAL", "REGIONAL"], var.availability_type)
    error_message = "availability_type must be ZONAL or REGIONAL."
  }
}

variable "activation_policy" {
  description = <<-EOT
    NEVER (stopped) or ALWAYS (running). dev/stage default to NEVER —
    a stopped instance bills storage only, the largest cost-cap lever
    (cost-model.md §5 lever 1). Set to ALWAYS during a deploy/test window.
  EOT
  type        = string
  default     = "NEVER"
  validation {
    condition     = contains(["ALWAYS", "NEVER"], var.activation_policy)
    error_message = "activation_policy must be ALWAYS or NEVER."
  }
}

variable "backup_retention_days" {
  description = "Number of automated daily backups to retain. dev=7."
  type        = number
  default     = 7
}

variable "pitr_log_days" {
  description = "Days of write-ahead-log retention for point-in-time recovery. dev=1."
  type        = number
  default     = 1
}

variable "deletion_protection" {
  description = "Cloud SQL deletion protection. ON in every env including dev (architecture §10 / §8 — free, kept on everywhere)."
  type        = bool
  default     = true
}

variable "network_id" {
  description = "VPC id the instance attaches its private IP to (from the network module)."
  type        = string
}

variable "private_services_connection" {
  description = <<-EOT
    The service-networking connection id from the network module. The instance
    depends_on this so the private-IP peering exists before the instance is
    created.
  EOT
  type        = string
}

variable "databases" {
  description = <<-EOT
    Logical databases to create on the instance. Default is the eight from
    architecture §10 — the four prod-named DBs plus their _dev rehearsal
    mirrors, matching the local setup-local-pg.sh model.
  EOT
  type        = list(string)
  default = [
    "mh_app", "mh_app_dev",
    "mh_docs", "mh_docs_dev",
    "mh_sites", "mh_sites_dev",
    "mh_conflux", "mh_conflux_dev",
  ]
}

variable "iam_database_users" {
  description = <<-EOT
    IAM-authenticated database users — service-account emails mapped to the
    two login roles (mh_api, mh_migrator) via Cloud SQL IAM auth. No passwords
    on the runtime path (architecture §10). The env root passes the runtime
    + migrator SA emails here.
  EOT
  type        = list(string)
  default     = []
}

variable "labels" {
  description = "Caller labels merged with the module's standing label set."
  type        = map(string)
  default     = {}
}
