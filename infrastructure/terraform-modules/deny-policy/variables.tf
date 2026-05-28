###############################################################################
# deny-policy · variables
#
# The org-scope IAM Deny policy that blocks the PAM approver agent from every
# IAM-mutation, setIamPolicy, and PAM-mutation path (architecture §11,
# identity-access-module-spec §4). It cannot escalate itself.
###############################################################################

variable "org_id" {
  description = "Numeric GCP organization id the Deny policy attaches to."
  type        = string
}

variable "denied_principal" {
  description = <<-EOT
    The principal:// identifier of the agent SA being denied. Form:
    principal://iam.googleapis.com/projects/-/serviceAccounts/<sa-email>.
  EOT
  type        = string
}

variable "policy_name" {
  description = "Deny policy resource id."
  type        = string
  default     = "pam-agent-no-self-escalation"
}
