# log-sinks · Terraform module

**Cloud Logging sinks** that route operational logs into BigQuery for the
operational logging track.

## Two log tracks, one routes through here

Mad Hare runs two-track logging:

1. **Business events** — `audit.events` rows written by `mh-api` into
   per-database audit schemas in Postgres. Daily partitions are archived
   to BigQuery by a Cloud Run job (`mh-archive-worker`). This track
   carries `tenant_id` + `project_id` and survives the runtime.
2. **Operational logs** — stdout/stderr from Cloud Run services + Cloud
   Logging emissions (Cloud SQL slow query log, VPC flow logs, etc.).
   These flow through `google_logging_project_sink` resources into the
   BigQuery `mh_ops_logs` dataset.

This module owns the operational track. It never crosses the
business-event track.

## Per-sink writer identity

Each sink has `unique_writer_identity = true`, producing a dedicated
service identity per sink. The module then grants
`roles/bigquery.dataEditor` on the destination dataset to **just that
identity** — not to a shared sink writer.

This is least-privilege per sink: a misconfigured sink filter can't
borrow another sink's permissions to write outside its intended dataset.

## Inputs

The caller passes a `map(object)` of sinks, each with `name`,
`description`, and a Cloud Logging `filter`. Sinks the env composition
typically configures:

| Sink | Filter |
|---|---|
| `cloud-run` | All Cloud Run revision + request logs |
| `cloud-sql` | Cloud SQL system logs + slow query log |
| `vpc-flow` | VPC flow log entries |
| `iam-policy-changes` | `protoPayload.methodName="SetIamPolicy"` audit events |

## See also

- [Architecture overview, §4 Data tier](../../architecture-overview.md)
- [ADR-0001 — Tiered storage](../../architecture-decisions/adr-0001-tiered-storage.md)
