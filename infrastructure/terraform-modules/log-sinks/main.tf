###############################################################################
# log-sinks · main
#
# Cloud Logging sinks → BigQuery (architecture §10). The operational logging
# track: Cloud Logging → BigQuery sink → mh_ops_logs. Never crosses the
# business-event track (Postgres → archive worker → *_audit datasets).
#
# Each sink gets a unique writer identity; that identity is then granted
# dataEditor on the destination dataset so the sink can write.
#
# Pure source — no provider block.
###############################################################################

resource "google_logging_project_sink" "this" {
  for_each = var.sinks

  project     = var.project_id
  name        = each.value.name
  description = each.value.description
  filter      = each.value.filter

  destination = "bigquery.googleapis.com/projects/${var.dataset_project_id}/datasets/${var.ops_logs_dataset_id}"

  # A dedicated service identity per sink — the right model for least
  # privilege; the identity is granted dataEditor below.
  unique_writer_identity = true

  bigquery_options {
    # Date-sharded tables off → use partitioned tables, the modern default.
    use_partitioned_tables = true
  }
}

# Grant each sink's writer identity permission to write to the dataset.
resource "google_bigquery_dataset_iam_member" "sink_writer" {
  for_each = var.sinks

  project    = var.dataset_project_id
  dataset_id = var.ops_logs_dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = google_logging_project_sink.this[each.key].writer_identity
}
