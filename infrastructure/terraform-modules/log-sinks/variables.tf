###############################################################################
# log-sinks · variables
#
# Project-level Cloud Logging sinks routing operational logs to a BigQuery
# dataset (architecture §10 — two-track logging, operational track →
# mh_ops_logs).
###############################################################################

variable "project_id" {
  description = "Env project the sinks are defined in."
  type        = string
}

variable "environment" {
  description = "Environment tag (dev|stage|prod)."
  type        = string
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment must be dev, stage, or prod."
  }
}

variable "dataset_project_id" {
  description = "Project that owns the destination BigQuery dataset. Same as project_id when the dataset is env-local."
  type        = string
}

variable "ops_logs_dataset_id" {
  description = "BigQuery dataset id receiving operational logs. Convention mh_ops_logs (from the bigquery module)."
  type        = string
}

variable "sinks" {
  description = <<-EOT
    Map of sink key → definition. Each creates one google_logging_project_sink
    routing matching log entries to the mh_ops_logs dataset. `filter` is a
    Cloud Logging filter expression.
  EOT
  type = map(object({
    name        = string
    description = string
    filter      = string
  }))
}

variable "labels" {
  description = "Caller labels (carried for parity — sinks do not take labels)."
  type        = map(string)
  default     = {}
}
