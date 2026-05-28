###############################################################################
# pam-entitlements · main
#
# PAM entitlements (architecture §11, identity-access-module-spec §3). Each
# entitlement: an eligible group, a max duration, an optional justification
# regex, an approval workflow (one or two steps), and the IAM role bindings
# the grant confers.
#
# Under dev-only, the env composition passes a single-entitlement list
# (proj-owner-elevation-dev — the only no-approval entitlement, since dev has
# no production data). The other twelve are authored but activate with
# stage/prod.
#
# Pure source — no provider block.
###############################################################################

locals {
  entitlement_map = {
    for e in var.entitlements :
    e.entitlement_id => e
  }
}

resource "google_privileged_access_manager_entitlement" "this" {
  for_each = local.entitlement_map

  parent               = var.parent
  location             = "global"
  entitlement_id       = each.key
  max_request_duration = each.value.max_request_duration

  eligible_users {
    principals = ["group:${each.value.eligible_group_email}"]
  }

  # Free-form (still regex-checked by PAM) justification for every
  # approval-required entitlement.
  requester_justification_config {
    dynamic "not_mandatory" {
      for_each = each.value.requires_approval ? [] : [1]
      content {}
    }
    dynamic "unstructured" {
      for_each = each.value.requires_approval ? [1] : []
      content {}
    }
  }

  privileged_access {
    gcp_iam_access {
      resource_type = "cloudresourcemanager.googleapis.com/Project"
      resource      = var.parent != null ? replace(var.parent, "/locations/global", "") : null

      dynamic "role_bindings" {
        for_each = each.value.role_bindings
        content {
          role                 = role_bindings.value.role
          condition_expression = role_bindings.value.condition
        }
      }
    }
  }

  # Approval workflow — only present when the entitlement requires approval.
  dynamic "approval_workflow" {
    for_each = each.value.requires_approval ? [1] : []
    content {
      manual_approvals {
        require_approver_justification = true

        dynamic "steps" {
          for_each = range(each.value.approval_steps)
          content {
            approvals_needed = 1
            approvers {
              principals = concat(
                [for g in each.value.approver_group_emails : "group:${g}"],
                each.value.include_agent_approver && var.agent_approver_sa_email != ""
                ? ["serviceAccount:${var.agent_approver_sa_email}"]
                : [],
              )
            }
          }
        }
      }
    }
  }
}
