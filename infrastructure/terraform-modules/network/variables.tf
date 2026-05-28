###############################################################################
# network · variables
#
# Inputs for one per-env VPC: a single regional subnet, a private services
# access range for Cloud SQL peering, Cloud NAT for egress, and reserved (but
# unused) GKE secondary ranges. Environment-agnostic; the env root supplies the
# project, region, and CIDR plan from env-sizing-matrix.md §6.
###############################################################################

variable "project_id" {
  description = "GCP project that owns the VPC and all networking resources."
  type        = string
}

variable "region" {
  description = "GCP region for the subnet and Cloud NAT. Match the data tier (us-central1 in dev)."
  type        = string
  default     = "us-central1"
}

variable "environment" {
  description = "Environment tag (dev|stage|prod) used in resource names and labels."
  type        = string
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment must be dev, stage, or prod."
  }
}

variable "network_name" {
  description = "VPC name. Convention mh-vpc-<env> per architecture §9."
  type        = string
}

variable "subnet_cidr" {
  description = "Primary IPv4 CIDR for the regional subnet. dev=10.10.0.0/20 per env-sizing-matrix.md §6."
  type        = string
  validation {
    condition     = can(cidrhost(var.subnet_cidr, 0))
    error_message = "subnet_cidr must be a valid CIDR."
  }
}

variable "private_services_cidr" {
  description = <<-EOT
    CIDR allocated to private services access for Cloud SQL (and any other
    service-networking-peered service). dev=10.10.240.0/24 per
    env-sizing-matrix.md §6. Carved into a /24 so the peering range never
    collides with the workload subnet.
  EOT
  type        = string
  validation {
    condition     = can(cidrhost(var.private_services_cidr, 0))
    error_message = "private_services_cidr must be a valid CIDR."
  }
}

variable "gke_pods_cidr" {
  description = <<-EOT
    Secondary range reserved for a future GKE pod CIDR. Reserved-but-unused per
    architecture §9 — cheaper to reserve now than to rebuild the VPC later.
  EOT
  type        = string
  default     = "10.10.64.0/19"
  validation {
    condition     = can(cidrhost(var.gke_pods_cidr, 0))
    error_message = "gke_pods_cidr must be a valid CIDR."
  }
}

variable "gke_services_cidr" {
  description = "Secondary range reserved for a future GKE service CIDR. Reserved-but-unused."
  type        = string
  default     = "10.10.32.0/20"
  validation {
    condition     = can(cidrhost(var.gke_services_cidr, 0))
    error_message = "gke_services_cidr must be a valid CIDR."
  }
}

variable "labels" {
  description = "Caller labels merged with the module's standing label set."
  type        = map(string)
  default     = {}
}
