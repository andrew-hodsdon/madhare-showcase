###############################################################################
# network · outputs
###############################################################################

output "network_id" {
  description = "Fully-qualified VPC id (projects/<project>/global/networks/<name>). Consumed by cloud-sql, gce-redis, cloud-run modules."
  value       = google_compute_network.this.id
}

output "network_self_link" {
  description = "VPC self_link."
  value       = google_compute_network.this.self_link
}

output "network_name" {
  description = "VPC name."
  value       = google_compute_network.this.name
}

output "subnet_id" {
  description = "Regional subnet id. Consumed by cloud-run (Direct VPC egress) and gce-redis."
  value       = google_compute_subnetwork.primary.id
}

output "subnet_self_link" {
  description = "Regional subnet self_link."
  value       = google_compute_subnetwork.primary.self_link
}

output "private_services_connection" {
  description = <<-EOT
    The service-networking connection resource id. Cloud SQL must depend on
    this so its private IP is not provisioned before the peering exists.
  EOT
  value       = google_service_networking_connection.private_services.id
}

output "private_services_range_name" {
  description = "Name of the reserved private-services-access address range."
  value       = google_compute_global_address.private_services.name
}
