# deny-policy · Terraform module

An **organization-scope IAM Deny policy** that blocks one specific
service account — the PAM approver agent — from every self-escalation
path.

## Why this exists

The PAM approver agent **approves** PAM elevation requests according to
policy. To do that it needs `roles/privilegedaccessmanager.approver`
on the PAM grant resource. It does **not** need IAM mutation, custom role
authoring, project `setIamPolicy`, or PAM entitlement mutation.

An attacker who compromises the agent would chain those permissions to
self-escalate. The Deny policy makes that chain mechanically impossible
even if the agent's role grants are misconfigured upstream.

## Denied permissions

The full list is in [`main.tf`](./main.tf). Categories:

- **SA mutation** — `serviceAccounts.create/update/delete`,
  `setIamPolicy`, `actAs`, `serviceAccountKeys.create/delete`.
- **Custom role authoring** — `roles.create/update/delete/undelete`.
- **Resource-policy mutation** — `projects.setIamPolicy`,
  `folders.setIamPolicy`, `organizations.setIamPolicy`.
- **PAM mutation** — `entitlements.create/update/delete`.
- **Self-removal** — `denypolicies.create/update/delete` (the agent
  cannot delete the policy that constrains it).

## Scope

- **Single denied principal** — the agent SA, by
  `principal://iam.googleapis.com/projects/-/serviceAccounts/<sa-email>`.
- **No exception principals.** The agent is the only subject; no carve-outs.
- **Org-scoped** — attaches to
  `cloudresourcemanager.googleapis.com/organizations/<org-id>`.

## See also

- [Architecture overview, §5 Identity and access](../../architecture-overview.md)
- [Case study 1 — IAM Deny policies on the PAM approver SA](../../../case-studies/01-greenfield-gcp.md)
