# Application infrastructure: networking, database and certificate milestone

The application root currently calls the VPC, security, database and ACM modules. ECR is configured separately in [the registry root](registry/README.md) for importing the retained repository. ALB and ECS module folders are still scaffolds. This is not yet the complete ECS deployment.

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

No state, private variable files or saved plans should be shared. Share only the resource addresses, action counts and sanitized errors. No apply is included here; review the plan first. The layout now includes networking, security groups, private PostgreSQL and a DNS-validated ACM certificate, with no NAT, ECS or ALB resources yet. If none of these application resources has been applied, the expected combined count is 34 additions, no changes and no deletions. If earlier resources were already applied, expect fewer additions; always review the actual addresses and actions. RDS, secrets, backups and logs incur charges after apply, so do not apply before reviewing current costs and a teardown window.

Backend access requires appropriately scoped bucket/state/lock permissions. The optional bootstrap recovery grants are not the routine backend permissions. Provider configuration uses your existing temporary profile internally; never put credentials in `.tf` files or backend arguments.

## Offline checks

Formatting, validation, five VPC mock tests, three security mock tests, seven database mock tests and six ACM mock tests have passed in an isolated source-only container without AWS credentials or network access. Inputs were fictional; no live network or backend operation was performed. These checks do not verify account quotas, AZ availability, permissions, costs or the eventual live deployment.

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

The [ACM module](modules/acm/README.md) requests and validates a new London certificate for `tm.canopyops.faraazmo.co.uk` using the existing public hosted zone. This implements the Terraform-created certificate requirement. It does not yet provide an HTTPS endpoint: the ALB listener, application DNS alias and healthy ECS service remain to be implemented and deployed.

The target remains the original ECSv1 acceptance brief, not the separate v2 SQS/Redis/WAF exercise. VPC, subnet, security, ECR, database and certificate source are implemented incrementally, and the owner verified S3 bootstrap/state locking setup. ALB/ECS, the three pipelines, final Terraform-managed HTTPS demo and working pipeline screenshots remain outstanding. Offline tests cannot mark those live acceptance criteria complete.

No existing hosted zone, delegation, ClickOps certificate or old validation CNAME is adopted or deleted by this module. Review any unexpected DNS collision before apply. Keep the new validation CNAME while its certificate remains in use for automatic renewal.
