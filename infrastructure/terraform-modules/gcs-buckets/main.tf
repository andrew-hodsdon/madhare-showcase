###############################################################################
# gcs-buckets · main
#
# Five capability-aligned buckets per env (ADR-0035, architecture §10). Each
# bucket carries the capability label of its primary owner; the prefix grammar
#   gs://<bucket>/<capability>/<class>/<path...>/sha256/<hash>/<object-name>
# is writer-enforced (not a bucket config).
#
# Common posture on every bucket: uniform bucket-level access, public access
# prevention enforced, versioning on, a noncurrent-version lifecycle rule.
#
# Pure source — no provider block.
###############################################################################

locals {
  default_labels = {
    managed-by  = "terraform"
    environment = var.environment
  }

  # The five buckets, keyed by capability namespace. The `capability` label on
  # each bucket is the primary-owner capability from the ADR-0035 ownership
  # table — NOT "infrastructure" — so cost + access reporting attributes the
  # bucket to the team that owns its data.
  buckets = {
    governance = {
      name       = "mh-governance-${var.environment}"
      capability = "corpus-governance"
      purpose    = "Docs, schemas, contracts, governance history, document bodies."
    }
    corpus = {
      name       = "mh-corpus-${var.environment}"
      capability = "data-engineering"
      purpose    = "Datasets and the ingested corpus."
    }
    runtime = {
      name       = "mh-runtime-${var.environment}"
      capability = "agent-operations"
      purpose    = "Agent runtime bundles and checkpoints."
    }
    logging = {
      name       = "mh-logging-${var.environment}"
      capability = "operator-experience"
      purpose    = "Tiered log storage."
    }
    external = {
      name       = "mh-external-${var.environment}"
      capability = "product-surface"
      purpose    = "External deliverables."
    }
  }
}

resource "google_storage_bucket" "this" {
  for_each = local.buckets

  project       = var.project_id
  name          = each.value.name
  location      = var.location
  storage_class = var.storage_class
  force_destroy = var.force_destroy

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = var.versioning_enabled
  }

  # Garbage-collect noncurrent versions; the live object is never deleted by
  # lifecycle. Retention classes per REF_storage_and_data_landscape.md.
  lifecycle_rule {
    condition {
      age        = var.noncurrent_version_age_days
      with_state = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  labels = merge(local.default_labels, var.labels, {
    capability = each.value.capability
    purpose    = each.key
  })
}
