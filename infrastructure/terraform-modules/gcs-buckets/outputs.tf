###############################################################################
# gcs-buckets · outputs
###############################################################################

output "bucket_names" {
  description = "Map of capability key (governance|corpus|runtime|logging|external) → bucket name."
  value       = { for k, b in google_storage_bucket.this : k => b.name }
}

output "bucket_urls" {
  description = "Map of capability key → gs:// URL."
  value       = { for k, b in google_storage_bucket.this : k => b.url }
}

output "bucket_self_links" {
  description = "Map of capability key → bucket self_link."
  value       = { for k, b in google_storage_bucket.this : k => b.self_link }
}
