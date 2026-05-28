###############################################################################
# pam-entitlements · variables
#
# PAM entitlements catalog for a given scope (architecture §11, identity-
# access-module-spec §3). One invocation per scope; receives the list of
# entitlements that apply at that scope.
###############################################################################

variable "parent" {
  description = <<-EOT
    Fully-qualified parent, e.g.
    'projects/madhare-platform-dev/locations/global',
    'organizations/<ORG_ID>/locations/global'.
  EOT
  type        = string
}

variable "entitlements" {
  description = "List of entitlement definitions. Each matches the identity-access-module-spec §3 catalog row format."
  type = list(object({
    entitlement_id         = string
    max_request_duration   = string # e.g. "7200s"
    eligible_group_email   = string
    requires_approval      = bool
    justification_pattern  = optional(string)
    approver_group_emails  = optional(list(string), [])
    include_agent_approver = optional(bool, false)
    approval_steps         = optional(number, 1)
    role_bindings = list(object({
      role      = string
      condition = optional(string)
    }))
  }))
}

variable "agent_approver_sa_email" {
  description = "Service-account email of the pam-approver-agent. Used only for entitlements with include_agent_approver = true."
  type        = string
  default     = ""
}
