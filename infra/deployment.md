# Reviewed first-deployment runbook

Run commands yourself from CanopyOps-ECS in an authenticated session. The coding assistant has not used AWS credentials or read private inputs/state/plans for this implementation. No resources or tasks have been created by offline tests.

## 1. Preflight and complete plan

Confirm current spend, credits and a newly supervised teardown deadline; previous rehearsal windows are not reusable. Verify the retained repository still contains the chosen runnable amd64 digest and its native ECR scan completed with zero HIGH/CRITICAL findings. The default digest was manually verified on 8 December, not reverified today. Scan-on-push, Terraform init and successful unit tests are not substitute evidence.

```bash
aws ecr describe-image-scan-findings \
  --repository-name canopyops-ecsv1/api \
  --image-id imageDigest=sha256:78f9867896b0f6af45fe06e8f72decfdaf9d58fcda18c65616aaefd789491053 \
  --region eu-west-2 --profile canopy-terraform \
  --query '{Status:imageScanStatus.status,Completed:imageScanFindings.imageScanCompletedAt,Counts:imageScanFindings.findingSeverityCounts}' \
  --output json --no-cli-pager

AWS_PROFILE=canopy-terraform terraform -chdir=infra init -input=false
AWS_PROFILE=canopy-terraform terraform -chdir=infra plan -input=false -out=complete-review.tfplan
```

Saved plans can contain sensitive data. Keep them private, never commit them, never post raw JSON/state and never apply an earlier checkpoint plan. Review all changes, scoped IAM, public exposure, log settings, current engine/class availability and costs. Default initial API count must be zero. ALB access logging remains explicitly disabled until an approved bucket is supplied; seven-day service/RDS logs are not an equivalent request audit trail. TFLint Terraform-language checks passed, but the HIGH/CRITICAL Trivy gate still reports the public ALB and global TCP 443 egress. Review security-review.md; no active exception exists. AWS-ruleset linting, current checks and CI gates remain to be configured/verified before final release acceptance; mocks are not a compliance scan.

Only after separate approval should the owner apply that exact fresh reviewed plan. If an apply fails or state changes, inspect sanitized errors and regenerate a plan; do not blindly untaint, force-unlock, remove state entries or retry a stale plan.

## 2. Secret population and SQL initialization

After provisioning, inspect only selected metadata with `terraform -chdir=infra output -json ecs` and `terraform -chdir=infra output -json database` in your own session. Use their exact new ARNs, subnet IDs and group, not the previous canopyops-demo cluster or ClickOps task revisions.

The new reader/writer containers are empty. Use the Secrets Manager console and a password manager to store distinct random passwords of 24 to 128 characters as JSON values under the key `password`. Do not put values in Terraform, command arguments, shell history, screenshots, GitHub or this chat. RDS manages the administrator secret; do not copy its value into either application secret.

Run exactly one bootstrap task using the exact bootstrap definition ARN from the ECS output:

```bash
aws ecs run-task \
  --cluster canopyops-ecsv1 \
  --task-definition '<bootstrap definition ARN from ecs output>' \
  --launch-type FARGATE --platform-version 1.4.0 --count 1 \
  --network-configuration 'awsvpcConfiguration={subnets=[<public-a ID>,<public-b ID>],securityGroups=[<application SG ID>],assignPublicIp=ENABLED}' \
  --region eu-west-2 --profile canopy-terraform \
  --query '{Tasks:tasks[].taskArn,Failures:failures[].reason}' \
  --output json --no-cli-pager
```

Replace placeholders with metadata only. Check it reaches STOPPED with container exit code 0; bootstrap is a one-off job, not a service. Confirm the sanitized success message and required SQL grants privately. The initializer intentionally refuses an existing schema/roles; do not rerun it casually or relax its guard to overwrite a database. It initializes fresh synthetic data storage, not a migration of your preserved local readings.

Review and apply a fresh plan setting `enable_database_bootstrap = false` while keeping API count zero. This removes the bootstrap execution role/policy and forgets the retained definition; historical definition metadata may remain due to skip_destroy but cannot run without its removed execution role. Keep the writer/API roles restricted to their own secrets.

## 3. Bounded writer and API activation

Run exactly one writer task, using its exact definition ARN and the same public subnet/application-group network configuration. Default behaviour is twelve cycles, then exit 0. This produces fresh synthetic readings for the demo; it is not continuous ingestion. For a longer demo, review a new bounded cycles/interval configuration first.

After verified SQL and secret setup, review a plan with `enable_database_bootstrap = false`, `database_initialized = true`, `runtime_secrets_ready = true`, `api_desired_count = 1`. Keep these flags consistent across subsequent operations; passing a one-off CLI override does not change source defaults. Store ordinary private deployment inputs separately if needed; do not ask the assistant to open them. No password values belong in those inputs.

Apply only after approval. Confirm the expected PRIMARY definition and successful rollout, healthy ALB target, verified HTTPS readiness without -k, dashboard/history and reader/writer separation. Keep the API reader-only. Capture the browser with the HTTPS hostname, task/target health and relevant monitoring graphs; remember local Prometheus and Grafana evidence too.

## 4. Recovery, evidence and teardown

Establish a healthy baseline, then measure HTTPS requests during a controlled successful deployment. Separately rehearse a deliberately failed release/rollback under supervision. Deployment settings alone do not prove recovery or zero downtime. RDS Single-AZ does not provide a failover standby; snapshot restore is a different recovery exercise.

Before the approved deadline, review disabling ALB and database deletion protection in an apply, choose an unused final snapshot name and review the application destroy plan. Preserve bootstrap, ECR, hosted-zone/delegation and local volumes. Application ACM/CNAME/A-alias resources are owned by this application state; do not delete the retained ClickOps certificate or old validation records. Final snapshots and retained foundation storage may continue billing; review them separately. Avoid deleting all account resources by name prefix or removing state to hide leftovers.

CI/CD image publishing, protected Terraform deployment and manual destroy workflows plus their successful screenshots remain required for the complete ECSv1 submission. Nothing in this runbook authorizes the assistant to authenticate, apply, retrieve secret values or push to GitHub.
