# Terraform CI/CD

## Workflows

- `terraform-checks.yml`: parallel checks for application, bootstrap and registry roots. Format check, backend-free init, validate, mock tests, TFLint and HIGH/CRITICAL security scan. Same-repository PRs can then request an approved read-only AWS plan; fork PRs never receive AWS access.
- `deploy.yml`: manually start from merged main, select the reviewed image digest and task count, run checks, generate a fresh plan, approve it, then apply that exact saved plan. No automatic provisioning on every push.
- `terraform-destroy.yml`: manually start on main, type `DESTROY canopyops-ecsv1` and explicitly consent to deleting ALB access logs/versions. Review/approve preparation (stop API, disable ALB/RDS protection, set a unique final snapshot name and log deletion flag). A fresh delete-only plan then needs separate approval before application destruction.

The small `terraform_plan.py` helper keeps raw output private, summarizes only resource addresses/actions, checks operation boundaries, and binds apply to the plan checksum, source commit and workflow run. Plans expire after two hours; stale state is also rejected by Terraform. Apply never silently replans. Use the sanitized summary for review and inspect the private plan separately when field-level review is needed.

The composite setup action always initializes `application/terraform.tfstate`. Deploy/destroy never run against `infra/bootstrap` or `infra/registry`. State bucket, retained ECR repository, OIDC publishing setup and externally managed DNS zone remain outside the application stack. The application-owned certificate/alias, database and runtime secret containers are in teardown scope. RDS keeps a final snapshot; secret recovery windows remain enabled. These retained items can still incur charges.

## Owner setup before running

Configure GitHub environments **before** starting workflows:

| Environment | Required reviewers | Allowed branches |
| --- | --- | --- |
| `terraform-plan` | Required | Explicit trusted same-repository PR branches |
| `terraform-deploy` | Required | Custom policy: only `main`, no tags |
| `terraform-destroy` | Required | Custom policy: only `main`, no tags |

The helper fails closed if required reviewers are missing or apply environments are not main-only. Set reviewers to project owner/maintainer; enable prevent-self-review if a second reviewer is available. GitHub required-reviewer availability depends on repository visibility/plan. If unavailable, keep deployment manual rather than removing approval checks.

Create separate OIDC roles and set Actions variables:

| Variable | Scope |
| --- | --- |
| `TF_PLAN_ROLE_ARN` | Read infrastructure metadata; read application state; write/delete only its `.tflock`; write/read private `ci-plans/` objects. No infrastructure mutation or secret-value reads. |
| `TF_DEPLOY_ROLE_ARN` | Reviewed application provisioning/update, scoped task-role PassRole, application state write/lock and private plan reads. No state-bucket, registry or GitHub OIDC administration. |
| `TF_DESTROY_ROLE_ARN` | Application teardown/preparation, application state write/lock and private plan reads. No deletion of the state bucket, retained ECR or shared OIDC provider. |
| `APPLICATION_IMAGE_DIGEST` | Current deployed immutable digest; destroy preparation must not change task definitions. |
| `TF_API_DESIRED_COUNT` | Current desired count (`0` or `1`) for PR review plans. |
| `TF_DATABASE_READY` | `true` only after schema/reader/writer checks; keep false before initialization. |

These role ARNs are separate from `ECR_PUBLISH_ROLE_ARN`. Roles must allow two-hour sessions to match setup. Use exact OIDC subjects: the plan role allows merged main plus the `terraform-plan` environment; deploy/destroy roles trust only their respective environment subjects. Restrict audience to `sts.amazonaws.com`, account to 667819981432 and this repository's actual ID-bearing or legacy subject format. No wildcard repository trust or stored AWS keys.

These workflows do not create roles or configure branch protection/GitHub environments remotely. Role policies require owner review against the actual application resources and permission boundaries; do not attach AdministratorAccess to make a failed run pass. Configure main branch protection to require PR review and all application/three Terraform matrix checks. Authenticated PR planning is an approved review step, not a fork-executable check.

## Private plans

Plans are stored with the retained customer-managed KMS key in the existing private state bucket at `ci-plans/<repository ID>/<run ID>/<attempt>/`. Nothing uploads raw plans to GitHub artifacts, comments or logs. Keep all public access blocks and TLS-only bucket policy enabled. Provision scoped S3 access to this prefix separately from the application state key. Configure short current/noncurrent retention for **only `ci-plans/`** (for example one day); never apply expiry to state keys. Versioned delete markers alone do not purge old plans. Do not run production workflows until the private plan storage/retention and role access are configured.

A failed apply can leave partial infrastructure. Re-inventory and generate a new plan rather than applying the old one again or removing locks/state. If destroy preparation succeeds but later destruction fails, protection may remain off: either complete reviewed teardown or restore protection through a reviewed deploy plan. Do not force-unlock without verifying there is no active owner/run.

## Current blockers and validation limits

The public ALB and TCP 443 egress findings had owner-approved exceptions expiring on 17 December 2026. Historical Terraform checks #21 passed on 16 December; checks #22 failed on 17 December with those two findings reported again. The network exceptions were not renewed, and the security gate remains blocking. The separate ALB SSE-S3 compatibility exception is path-specific in `.trivyignore.yaml`; state uses a customer-managed KMS key. See `infra/security-review.md` for the current distinctions. Destroy cleanup does not depend on the application scan; destroy #1 subsequently passed its approvals and removal/retention checks. Parser/mock suites alone do not prove live authorization, and the completed runs do not prove every IAM action was tested. Explicit KMS-only write enforcement remains deferred.

No CI job runs database bootstrap or reads runtime passwords. Fresh database initialization remains a separately authorized one-off operation with temporary bootstrap access; activate the API only after verification. Review costs and a teardown window before provisioning. Workflows do not enforce a hard AWS spending cap or automatically tear down after a deadline.

## Post-deploy evidence

When API tasks are set to 1, a separate credential-free job runs curl against the public HTTPS /health and /health/ready endpoints. It requires HTTP 200 and the expected JSON status, verifies TLS, rejects redirects, and retries for up to about nine minutes total. Exhausted retries fail the workflow. Runs with zero API tasks are explicitly labeled provisioning-only and skip health checks.

The workflow remains manually triggered with workflow_dispatch; application CI and Terraform checks are triggered on PRs/pushes. A job summary records endpoint results and commit. After a real approved deployment succeeds, capture the Actions run showing checks, plan, approved apply and the green post-deploy job. No successful-run screenshot can be produced from offline validation. No Slack notification is configured.


State and plan encryption uses TF_STATE_KMS_KEY_ARN. Complete the [KMS migration](state-kms-migration.md), add the three Terraform OIDC roles to the approved key-user list, and configure the GitHub variable before running these workflows. The ECR publishing role does not need state-key access.
