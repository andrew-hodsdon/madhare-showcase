###############################################################################
# deny-policy · main
#
# Org-scope IAM Deny policy (architecture §11, identity-access-module-spec §4).
# The PAM approver agent approves grants — it must never be able to mutate
# IAM, author roles, run setIamPolicy on any project/folder/org, mutate PAM
# entitlements/settings, or delete the very Deny policy that constrains it.
#
# Single denied principal (the agent SA), no exception principals — the agent
# is the only subject so no carve-out is required.
#
# Pure source — no provider block.
###############################################################################

resource "google_iam_deny_policy" "no_self_escalation" {
  parent       = urlencode("cloudresourcemanager.googleapis.com/organizations/${var.org_id}")
  name         = var.policy_name
  display_name = "Deny PAM approver agent from modifying IAM, roles, or PAM entitlements"

  rules {
    description = "Block IAM and PAM mutations by the PAM approver SA."
    deny_rule {
      denied_principals = [var.denied_principal]

      denied_permissions = [
        # Service account / key creation paths.
        "iam.googleapis.com/serviceAccounts.create",
        "iam.googleapis.com/serviceAccounts.update",
        "iam.googleapis.com/serviceAccounts.delete",
        "iam.googleapis.com/serviceAccounts.setIamPolicy",
        "iam.googleapis.com/serviceAccounts.actAs",
        "iam.googleapis.com/serviceAccountKeys.create",
        "iam.googleapis.com/serviceAccountKeys.delete",

        # Custom role authoring.
        "iam.googleapis.com/roles.create",
        "iam.googleapis.com/roles.update",
        "iam.googleapis.com/roles.delete",
        "iam.googleapis.com/roles.undelete",

        # Project / folder / org IAM policy mutation — the self-targeted
        # vector. The agent must never setIamPolicy on a resource whose new
        # policy includes itself.
        "resourcemanager.googleapis.com/projects.setIamPolicy",
        "resourcemanager.googleapis.com/folders.setIamPolicy",
        "resourcemanager.googleapis.com/organizations.setIamPolicy",

        # PAM mutation — the agent approves grants; it must not create or
        # alter entitlements or change PAM org settings.
        "privilegedaccessmanager.googleapis.com/entitlements.create",
        "privilegedaccessmanager.googleapis.com/entitlements.update",
        "privilegedaccessmanager.googleapis.com/entitlements.delete",

        # IAM Deny policy mutation — the agent must not remove the policy
        # that constrains it.
        "iam.googleapis.com/denypolicies.create",
        "iam.googleapis.com/denypolicies.update",
        "iam.googleapis.com/denypolicies.delete",
      ]
    }
  }
}
