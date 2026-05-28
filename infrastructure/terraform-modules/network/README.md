# network · Terraform module

One **VPC per environment**.

## What it provisions

- `google_compute_network` — the VPC, `auto_create_subnetworks = false`.
- `google_compute_subnetwork` — one regional subnet with two reserved
  secondary ranges for a future GKE deployment.
- `google_compute_global_address` + `google_service_networking_connection`
  — the private services access (PSA) peering range Cloud SQL attaches to.
- `google_compute_router` + `google_compute_router_nat` — Cloud NAT for
  egress from private-IP-only workloads.
- Two firewall rules:
  - `allow_internal` — tcp/udp/icmp inside the VPC's CIDR ranges.
  - `allow_iap_ssh` — port 22 from `35.235.240.0/20` (the IAP TCP
    forwarding source range). No public SSH.

## Posture

- **Private IP only on every workload.** The VPC has no public-IP
  subnets; the Cloud NAT is the only public surface.
- **VPC flow logs ON** at 50% sampling, 15-minute aggregation.
- **GKE pod + service ranges reserved** but unused — cheaper to reserve
  now than to rebuild the VPC if GKE becomes the right deploy target
  later.

## See also

- [Architecture overview, §3 Network](../../architecture-overview.md)
