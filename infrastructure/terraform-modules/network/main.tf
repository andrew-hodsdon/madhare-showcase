###############################################################################
# network · main
#
# One VPC per env (architecture §9). Components:
#   - google_compute_network          — the VPC, no auto subnets
#   - google_compute_subnetwork       — one regional subnet + 2 reserved
#                                       secondary ranges (GKE pods/services)
#   - google_compute_global_address   — the /24 reserved for private services
#                                       access (Cloud SQL peering)
#   - google_service_networking_connection — the VPC peering to
#                                       servicenetworking.googleapis.com
#   - google_compute_router + _router_nat  — Cloud NAT for egress; no resource
#                                       gets a public IP
#   - google_compute_firewall         — allow internal traffic + IAP SSH to
#                                       the Redis VM
#
# Pure source — no provider block; the env root wires providers.
###############################################################################

locals {
  default_labels = {
    managed-by  = "terraform"
    capability  = "infrastructure"
    environment = var.environment
    component   = "network"
  }
  labels = merge(local.default_labels, var.labels)
}

# --------------------------------------------------------------------------- #
# VPC + subnet
# --------------------------------------------------------------------------- #

resource "google_compute_network" "this" {
  project                         = var.project_id
  name                            = var.network_name
  auto_create_subnetworks         = false
  routing_mode                    = "REGIONAL"
  delete_default_routes_on_create = false
  description                     = "Mad Hare ${var.environment} VPC. One regional subnet; private-IP only; egress via Cloud NAT."
}

resource "google_compute_subnetwork" "primary" {
  project       = var.project_id
  name          = "${var.network_name}-subnet"
  region        = var.region
  network       = google_compute_network.this.id
  ip_cidr_range = var.subnet_cidr

  # Required for Direct VPC egress + good operational hygiene.
  private_ip_google_access = true

  # GKE pod/service ranges — reserved but unused (architecture §9).
  secondary_ip_range {
    range_name    = "${var.network_name}-gke-pods"
    ip_cidr_range = var.gke_pods_cidr
  }
  secondary_ip_range {
    range_name    = "${var.network_name}-gke-services"
    ip_cidr_range = var.gke_services_cidr
  }

  log_config {
    aggregation_interval = "INTERVAL_15_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# --------------------------------------------------------------------------- #
# Private services access — Cloud SQL peering
#
# Cloud SQL with a private IP attaches over a VPC peering to
# servicenetworking.googleapis.com. The peering needs a pre-allocated address
# range; google_service_networking_connection establishes the peering itself.
# --------------------------------------------------------------------------- #

resource "google_compute_global_address" "private_services" {
  project       = var.project_id
  name          = "${var.network_name}-psa-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = cidrhost(var.private_services_cidr, 0)
  prefix_length = tonumber(split("/", var.private_services_cidr)[1])
  network       = google_compute_network.this.id
  description   = "Private services access range for Cloud SQL peering (${var.environment})."
}

resource "google_service_networking_connection" "private_services" {
  network                 = google_compute_network.this.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services.name]
}

# --------------------------------------------------------------------------- #
# Cloud NAT — egress for private-IP-only resources
#
# Cost note (cost-model.md §5 lever 8): Cloud NAT is a near-fixed ~$32/month if
# left allocated. dev egress is intermittent; the NAT is created with the env
# and is a documented tuning lever — it can be destroyed when the env is off.
# --------------------------------------------------------------------------- #

resource "google_compute_router" "this" {
  project = var.project_id
  name    = "${var.network_name}-router"
  region  = var.region
  network = google_compute_network.this.id
}

resource "google_compute_router_nat" "this" {
  project = var.project_id
  name    = "${var.network_name}-nat"
  router  = google_compute_router.this.name
  region  = var.region

  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# --------------------------------------------------------------------------- #
# Firewall — allow internal traffic + IAP-scoped SSH to the Redis VM
#
# No public ingress. IAP SSH (35.235.240.0/20) lets an operator reach the
# Redis VM for maintenance without a public IP.
# --------------------------------------------------------------------------- #

resource "google_compute_firewall" "allow_internal" {
  project = var.project_id
  name    = "${var.network_name}-allow-internal"
  network = google_compute_network.this.id

  description = "Allow all traffic between resources inside the VPC."

  allow {
    protocol = "tcp"
  }
  allow {
    protocol = "udp"
  }
  allow {
    protocol = "icmp"
  }

  source_ranges = [
    var.subnet_cidr,
    var.private_services_cidr,
    var.gke_pods_cidr,
    var.gke_services_cidr,
  ]
}

resource "google_compute_firewall" "allow_iap_ssh" {
  project = var.project_id
  name    = "${var.network_name}-allow-iap-ssh"
  network = google_compute_network.this.id

  description = "Allow SSH from the IAP forwarding range only — no public SSH."

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  # IAP TCP forwarding source range — stable, Google-published.
  source_ranges = ["35.235.240.0/20"]
}
