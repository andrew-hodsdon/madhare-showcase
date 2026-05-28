# pam-entitlements · Terraform module

PAM (Privileged Access Manager) **entitlement catalog** — one invocation
per scope. Receives the list of entitlements that apply at that scope
and provisions each as a `google_privileged_access_manager_entitlement`.

## What an entitlement is

A timeboxed, role-conferring grant that an eligible group member can
**request** and an approver workflow can **grant**. Each entitlement
declares:

- **Eligible group** — the Workspace group whose members can request the
  grant.
- **Max duration** — how long the grant lives once approved (e.g.
  `7200s`). At expiry, the role binding falls off automatically.
- **Justification** — required, regex-checked free-form (for
  approval-required entitlements) or not required (for the dev-only
  no-approval entitlement).
- **Approval workflow** — zero (auto-grant), one-step, or two-step manual
  approval. Approvers are Workspace groups; the PAM approver agent SA can
  be included as one of the approvers.
- **Role bindings** — the IAM roles the grant confers, with optional
  `condition` expressions.

## How entitlements are used in Mad Hare

The catalog has ~13 entitlements at full rollout. Examples:

- `proj-owner-elevation-dev` — `roles/owner` on the dev project, 2-hour
  max, auto-grant (no approval, dev only). Dev has no production data;
  the cost of friction is higher than the cost of an unauthorized grant.
- `cloud-sql-admin-prod` — `roles/cloudsql.admin` on the prod project,
  4-hour max, two-step approval (one peer + the agent), justification
  regex enforcing an incident ID.
- `iam-admin-org` — `roles/iam.securityAdmin` on the org, 1-hour max,
  two-step approval, never includes the agent in the approver list
  (humans only for org-IAM).

Under `dev-only`, the env composition passes a single-entitlement list
(`proj-owner-elevation-dev`). The other twelve are authored but activate
with `stage`/`prod`.

## See also

- [deny-policy module](../deny-policy/README.md) — the constraint on the
  agent approver
- [Architecture overview, §5 Identity and access](../../architecture-overview.md)
