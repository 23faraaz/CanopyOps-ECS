# ECS Fargate application runtime

`main.tf` creates a dedicated cluster, seven-day CloudWatch log group and API service. `iam.tf` defines scoped execution roles and a task role with no AWS API permissions. `tasks.tf` renders three modes of the same digest-pinned image. `variables.tf` validates inputs and activation gates. `outputs.tf` exposes identifiers for approved operator actions. Tests use fictional inputs and a mocked provider; they do not start tasks.

## Task modes and permission boundaries

| Mode | SQL user | Injected secrets | Starts automatically? |
| --- | --- | --- | --- |
| API | canopy_reader | Reader password only | Only when approved desired count becomes positive |
| Writer | canopy_writer | Writer password only | No; bounded one-off RunTask |
| Bootstrap | postgres | Managed master, reader and writer passwords | No; optional one-off RunTask |

The reusable module omits bootstrap by default. The application root explicitly enables its definition/role for initial provisioning, while API desired count remains zero. Creating a definition is not running it. Disable bootstrap access after successful SQL initialization; activation rejects a positive API count while bootstrap access remains enabled.

Execution roles belong to the ECS agent, not the container process. Each gets ECR authorization (resource `*` is required for that action), pull access to one repository, write access only to its own log-stream prefix and GetSecretValue only on the exact injected secret ARNs. Trust permits only ecs-tasks.amazonaws.com with account and regional SourceArn conditions. No static keys, SecretString lookup, registry password output, runtime master access or wildcard secret grant exists. The policy-free task role is shared because the SQL-only app needs no AWS API permissions.

Secrets use the JSON `password` selector on Fargate Linux platform 1.4.0. AWS-managed/default secret keys need no extra customer-key Decrypt grant here. If customer-managed keys are introduced later, review narrowly scoped KMS permissions rather than granting broad decrypt access. Injected passwords exist in process memory/environment at runtime; environment variables are not encryption. ECS Exec is disabled, and no environment-dump command is part of this workflow. Rotating a secret requires updating its SQL role consistently and replacing affected tasks; existing processes do not receive updated values automatically.

## Runtime and networking

All modes use an exact sha256 image reference, X86_64/Linux, 256 CPU units, 512 MiB, non-root UID 10001, read-only root filesystem and dropped Linux capabilities. API port 8000 and readiness checks are defined only for API mode. Ordinary database settings are generated from module inputs; secret values are never written into task-definition `environment` or Terraform state by this code.

Fargate uses public subnets with explicit public IPs and only the application group, because this design has no NAT or private endpoints. Inbound 8000 is restricted to the ALB by the security module. HTTPS egress is port-restricted but is not an AWS-domain allowlist. The database remains private and clients use verify-full with the image's public London RDS CA bundle. Container filesystems and the local PostgreSQL volume are unrelated; no local data volume is mounted into these tasks.

The log group and IAM stream prefix both derive from the same mode key, avoiding the previous bootstrap logging mismatch. Logs use a bounded non-blocking buffer; logs may drop if delivery stalls and the buffer fills. Logs can contain application metadata, so do not publish raw events or place secrets in request URLs. Enhanced Container Insights is disabled to avoid extra telemetry scope/cost; default ECS service metrics are not the same as application Prometheus metrics. Cloud Prometheus/Grafana collection has not been deployed.

## Activation and deployment behaviour

Defaults are zero API tasks, false SQL/secret attestations and a bounded writer (12 cycles, five seconds between cycles). Continuous writers are rejected, and configured duration cannot exceed thirty minutes. The current root pins the last ClickOps runnable image; its availability, architecture, provenance and current native ECR findings must be checked again before deployment. A digest is immutable identity, not a security certification.

To activate, the owner must verify SQL initialization and the two runtime secrets, remove bootstrap access and review a plan setting `database_initialized = true`, `runtime_secrets_ready = true` and `api_desired_count = 1`. Those flags record owner attestations, not automated proof. The root flags default to a safe stopped deployment. Remove bootstrap in a separate reviewed apply before activation so any unexpected deletions can be assessed independently.

The rolling service uses minimum healthy 100%, maximum 200%, ALB/container readiness checks and circuit-breaker rollback. Healthy rolling updates can temporarily run an additional task and incur its cost. Wait-for-steady-state is enabled, but after every update verify the expected task-definition ARN and PRIMARY rollout state: an automatic rollback may return a service to steady state on an older revision. A completed zero-task deployment is not proof of a working release. Establish a healthy baseline before attempting a failed-release rollback rehearsal.

Task definitions use skip_destroy to retain previous revisions for rollback. Historical definitions can remain after Terraform teardown without running compute; audit/deregister them deliberately after evidence/recovery requirements are satisfied. IAM roles and live services are still managed normally. Neither successful mocks nor rollout settings prove zero downtime: measure real HTTPS requests during a controlled redeployment and retain results before making that claim.

## Resource count and remaining work

With bootstrap enabled, this module adds thirteen entries: one cluster, one log group, one policy-free task role, three execution roles, three inline policies, three definitions and one service. Combined with the prior 39 entries, expect 52 additions if no application resources exist. Omitting bootstrap removes three of those entries. Data-source reads are not creates, and ECR/state buckets remain in separate states.

The source now covers the core ECSv1 infrastructure graph. It does not create the three required GitHub pipelines, prove live deployment or implement the separate v2 SQS/Redis/WAF brief. Live scan/cost/IAM review, protected provisioning, secret population, SQL initialization, activation, HTTPS/data verification, redeployment/recovery evidence and reviewed teardown remain separate checkpoints.

References: [task execution roles](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task_execution_IAM_role.html), [secret JSON-key injection](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/secrets-envvar-secrets-manager.html), [task trust scope](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-iam-roles.html).

## Offline verification

Terraform 1.17.2 / AWS provider 6.75.0 validation passed. All nine ECS mock cases and the complete-root mock case passed with fictional inputs and networking disabled. These exercise default stopped service, container hardening, secret/log/trust scopes, bootstrap access, activation gates, rolling deployment configuration and rejection of mutable image tags/continuous writers/foreign registries. TFLint Terraform-language checks passed on the complete source graph. The [pending security review](../../security-review.md) records two unsuppressed Trivy findings from the public-ALB/HTTPS-egress design; the IaC security gate is not yet passing.
