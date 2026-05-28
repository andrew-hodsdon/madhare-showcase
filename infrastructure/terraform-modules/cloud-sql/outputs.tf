###############################################################################
# cloud-sql · outputs
###############################################################################

output "instance_name" {
  description = "Cloud SQL instance name."
  value       = google_sql_database_instance.this.name
}

output "instance_connection_name" {
  description = <<-EOT
    The instance connection name (project:region:instance). Consumed by the
    Cloud SQL Auth Proxy / Cloud Run --add-cloudsql-instances and by the
    migrator job.
  EOT
  value       = google_sql_database_instance.this.connection_name
}

output "private_ip_address" {
  description = "The instance's private IPv4 address inside the VPC."
  value       = google_sql_database_instance.this.private_ip_address
}

output "self_link" {
  description = "Instance self_link."
  value       = google_sql_database_instance.this.self_link
}

output "database_names" {
  description = "List of logical database names created on the instance."
  value       = [for d in google_sql_database.this : d.name]
}

output "iam_user_names" {
  description = "List of IAM-authenticated database user names (SA-email-derived) created on the instance."
  value       = [for u in google_sql_user.iam : u.name]
}
