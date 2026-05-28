###############################################################################
# pam-entitlements · outputs
###############################################################################

output "entitlement_ids" {
  description = "Map of entitlement_id → fully-qualified entitlement resource name."
  value       = { for k, e in google_privileged_access_manager_entitlement.this : k => e.name }
}

output "agent_eligible_entitlements" {
  description = "Subset of entitlement_ids where include_agent_approver = true — the approver agent's allowlist."
  value = {
    for k, e in google_privileged_access_manager_entitlement.this :
    k => e.name
    if contains([for x in var.entitlements : x.entitlement_id if x.include_agent_approver], k)
  }
}
