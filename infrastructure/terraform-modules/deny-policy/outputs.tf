###############################################################################
# deny-policy · outputs
###############################################################################

output "deny_policy_id" {
  description = "The IAM Deny policy resource id."
  value       = google_iam_deny_policy.no_self_escalation.id
}

output "deny_policy_name" {
  description = "The Deny policy name."
  value       = google_iam_deny_policy.no_self_escalation.name
}
