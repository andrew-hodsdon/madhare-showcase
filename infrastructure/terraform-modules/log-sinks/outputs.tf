###############################################################################
# log-sinks · outputs
###############################################################################

output "sink_writer_identities" {
  description = "Map of sink key → writer identity (the service account string the sink writes as)."
  value       = { for k, s in google_logging_project_sink.this : k => s.writer_identity }
}

output "sink_names" {
  description = "Map of sink key → sink name."
  value       = { for k, s in google_logging_project_sink.this : k => s.name }
}
