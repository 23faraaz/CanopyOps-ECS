# Application infrastructure: complete ECSv1 source graph

The application root calls the VPC, security, database, ACM, ALB and ECS modules. ECR is configured separately in [the registry root](registry/README.md) for importing the retained repository. Core module source and wiring are implemented. The owner verified the Terraform-managed HTTPS deployment and ALB log delivery on 14 December 2026; automated deployment/destroy runs remain pending.

## How the files connect

`variables.tf` defines the London layout and other ordinary configuration. `main.tf` passes those values into `modules/vpc`. The child module builds networking and returns IDs through its outputs; root `outputs.tf` exposes the useful values. `providers.tf` selects the region, checks the account ID and supplies common tags. `backend.tf` selects encrypted S3 state with native locking; it does not create a bucket.

The VPC module uses named `for_each` keys, derives non-overlapping CIDRs, explicitly isolates database routing and restricts the default security group. See [its inputs, outputs and tests](modules/vpc/README.md). The [security module](modules/security/README.md) receives `module.vpc.vpc_id` and returns named groups for ALB, application and PostgreSQL. Separate rules allow ALB-to-API port 8000 and application-to-database port 5432; only ALB ports 80/443 accept public inbound traffic.

## Reviewed backend setup: run yourself

First finish bootstrap creation/migration and verify its plan reports no changes. From the CanopyOps-ECS repository root, in your authenticated WSL terminal:

```bash
AWS_PROFILE=canopy-terraform terraform -chdir=infra init \
  -backend-config='bucket=canopyops-ecsv1-tfstate-667819981432' \
  -backend-config='key=application/terraform.tfstate' \
  -backend-config='region=eu-west-2'

AWS_PROFILE=canopy-terraform terraform -chdir=infra plan -input=false
```

The key is deliberately different from `bootstrap/terraform.tfstate` and the future registry state. Never initialize this application root against the bootstrap key. If Terraform unexpectedly proposes state migration or replacement of existing resources, stop and review; do not use `-reconfigure` or `-migrate-state` blindly.

No state, private variable files or saved plans should be shared. Share only the resource addresses, action counts and sanitized errors. No apply is included here; review the plan first. The layout includes networking, scoped security groups, private PostgreSQL, ACM/ALB HTTPS routing and a stopped ECS service, with no NAT gateway. If none of these application resources has been applied, the expected initial count is 59 additions, no changes and no deletions with bootstrap definitions enabled and API desired count zero. If earlier resources were already applied, expect fewer additions; always review the actual addresses and actions. RDS, secrets, backups and logs incur charges after apply, so do not apply before reviewing current costs and a teardown window.

Backend access requires appropriately scoped bucket/state/lock permissions. The optional bootstrap recovery grants are not the routine backend permissions. Provider configuration uses your existing temporary profile internally; never put credentials in `.tf` files or backend arguments.

## Offline checks

Formatting, validation, five VPC mock tests, three security mock tests, seven database mock tests, six ACM mock tests, eight ALB mock tests, nine ECS mock tests and one complete-root mock case have passed in an isolated source-only container without AWS credentials or network access. Inputs were fictional; no live network or backend operation was performed. These checks do not verify account quotas, AZ availability, permissions, costs or the eventual live deployment.

Only explicitly selected `.tf` and `.tftest.hcl` source files were copied for those checks. Do not run tests in a folder containing private auto-loaded variable files. Lock files belong to the independent roots; commit the generated application lock file after initialization, but never `.terraform/` or state files.

## Database checkpoint

The [database module](modules/database/README.md) receives the isolated subnet map and only the PostgreSQL security-group ID. Defaults are private Single-AZ PostgreSQL 17.12, db.t4g.micro, 20 GiB encrypted gp3, seven-day backups, mandatory TLS, deletion protection and a final snapshot. Terraform creates the initial `canopy` database but does not initialize tables or application roles. New reader/writer secret containers have no values. Future ECS services must remain stopped until runtime secrets and SQL initialization are verified.

Before apply, the owner must confirm the engine/class is currently offered in London and check for any leftover RDS log groups using metadata-only commands. Existing resources with the intended names require reviewed ownership/import rather than blind deletion. No live inventory was performed by the assistant. The application state remains separate from bootstrap and ECR.

```bash
aws logs describe-log-groups \
  --log-group-name-prefix /aws/rds/instance/canopyops-ecsv1-postgres/ \
  --region eu-west-2 --profile canopy-terraform \
  --query 'logGroups[].{Name:logGroupName,RetentionDays:retentionInDays}' \
  --output table --no-cli-pager
```

This command lists metadata only, not log events. Do not publish raw logs or secret values. See the module documentation for initialization boundaries and the separately approved deletion-protection/final-snapshot teardown sequence.

## ACM and ECSv1 acceptance

The [ACM module](modules/acm/README.md) requests and validates a new London certificate for `tm.canopyops.faraazmo.co.uk` using the existing public hosted zone. This implements the Terraform-created certificate requirement. The ALB listener and application DNS alias are now implemented in source, but a healthy ECS service and live HTTPS verification are still required.

The target remains the original ECSv1 acceptance brief, not the separate v2 SQS/Redis/WAF exercise. VPC, subnet, security, ECR, database and certificate source are implemented incrementally, and the owner verified S3 bootstrap/state locking setup. Core ECSv1 Terraform source is implemented, but the three pipelines, live Terraform-managed HTTPS deployment, recovery exercises and final screenshots remain outstanding. Offline tests cannot mark those live acceptance criteria complete.

No existing hosted zone, delegation, ClickOps certificate or old validation CNAME is adopted or deleted by this module. Review any unexpected DNS collision before apply. Keep the new validation CNAME while its certificate remains in use for automatic renewal.

## ALB checkpoint

The [ALB module](modules/alb/README.md) receives public subnet IDs, the ALB security group and the ACM validation-dependent certificate ARN. Both DNS modules share `local.application_hosted_zone` from one root lookup. HTTPS forwards to an IP target group on 8000 with `/health/ready`; HTTP redirects to the custom hostname over HTTPS. ECS will manage target registration, not manually entered IPs.

The new A alias has overwrite disabled and references the new ALB's DNS/canonical zone. Outputs are configuration metadata, not evidence of reachability. Until ECS tasks are healthy the application cannot serve requests, even after ALB provisioning.

ALB deletion protection defaults on. Access logging is enabled by default using a dedicated private, encrypted S3 bucket with seven-day expiry. See [access logging](modules/alb/access-logging.md) for delivery verification and evidence-preserving teardown. Existing external buckets remain an explicit override.

Keep earlier saved checkpoint plans unapplied. Generate a new plan for each source milestone; the eventual full deployment needs a fresh complete plan, security/cost review and a supervised teardown window.

## ECS and full-plan checkpoint

The [ECS module](modules/ecs/README.md) uses a dedicated canopyops-ecsv1 cluster, digest-pinned API/writer/bootstrap definitions, one policy-free task role and separate scoped execution roles. The root reads retained ECR metadata directly rather than reading another stack's state. Defaults provision bootstrap metadata but run no tasks. Activation is gated on owner-verified SQL/secrets and removal of bootstrap access.

The [deployment runbook](deployment.md) separates plan review, fresh scan/spend checks, approved provisioning, secret population, one-off initialization, bounded writer, activation, evidence and supervised teardown. Do not apply until the full plan and costs are reviewed. Live ALB log delivery, CI workflows and live tests are not implied by passing mock tests.

## Security scan status

TFLint Terraform-language checks passed. Offline Trivy HIGH/CRITICAL scanning still fails on the explicitly public ALB and application TCP 443 egress to any IP. See [the exact findings and proposed time-limited decisions](security-review.md). No active waivers or gate weakening were added. This must be reviewed before deployment; the complete source graph is not yet a passed security/release gate. Image findings, AWS permissions and actual network exposure remain separate live checks.


## CI/CD workflows

[Terraform CI/CD setup](../docs/terraform-cicd.md) covers static PR checks, approved PR planning, saved-plan deployment and a separately approved manual destroy. Configure roles, environments and private plan retention before running. Existing application security findings remain blocking. No workflow configures or bypasses GitHub branch protection automatically.
