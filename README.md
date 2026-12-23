# CanopyOps ECS

CanopyOps is an environmental monitoring demo built with Python and PostgreSQL. Four simulated woodland stations send temperature, humidity and soil-moisture readings. The dashboard shows current conditions, historical trends and incidents when thresholds are crossed.

I rebuilt the application on AWS ECS Fargate, first through the console and then with Terraform modules and GitHub Actions. The simpler data path is **generator → PostgreSQL → API → dashboard**. Prometheus and Grafana are available locally; this version has no SQS, Redis or separate analytics service.

**Status, 17 December 2026:** deployment and teardown have been demonstrated. The application infrastructure has been removed to control costs. The final encrypted RDS snapshot, ECR repository, Terraform state bucket, KMS key, GitHub OIDC provider and CI roles remain. The demo hostname is historical, not an always-on service.

## Application demo

The Terraform deployment served `https://tm.canopyops.faraazmo.co.uk` with an ACM certificate and verified HTTPS health checks. API and writer task definitions reached revision 5, the API service ran one task, and its ALB target was healthy. The final pre-teardown plan reported no changes.

![CanopyOps dashboard over HTTPS during the ClickOps demonstration](docs/evidence/https-dashboard-2026-12-08.png)

The image above is the original ClickOps demo at `canopyops.faraazmo.co.uk`. The later Terraform demo used the `tm` hostname. Its [dashboard capture](docs/evidence/canopyops-ecs-https-station-dashboard.webp) shows retained readings; the browser hides the scheme in that particular capture. A later HTTPS-visible screenshot was reviewed in the conversation, but its original file still needs adding.

The cloud generator runs for a fixed number of cycles and then exits. PostgreSQL retains the readings. After two minutes without fresh data, stations become offline and stale readings are excluded from live averages. This avoids presenting historical values as current telemetry and limits simulation costs. The API, database and ALB still incur charges while provisioned, so bounded generation and full teardown are separate cost controls.

## Local setup

Use Docker Desktop with Linux containers. This checkout deliberately uses an **existing initialized PostgreSQL volume** and secret files outside Git. It is a preserved-data setup, not an automatic fresh-database installer.

- External volumes: `canopyops_postgres-data`, `canopyops_prometheus-data`, `canopyops_grafana-data`.
- Compose references existing `pg_admin`, `pg_reader` and `pg_writer` files outside the repository. Adjust those file paths privately for your machine; never paste or commit their contents.
- See [database initialization](docs/rds-initialization.md) before attempting a fresh database. Do not create an empty replacement volume when preserving existing readings.

From the repository root in PowerShell:

```powershell
docker compose -f compose.yaml --env-file scripts/compose-inputs --profile generate up -d --build --wait
curl.exe --fail http://127.0.0.1:8001/health
curl.exe --fail http://127.0.0.1:8001/health/ready
```

Expected responses are `{"status":"ok"}` and `{"status":"ready"}`.

| Service | Address |
| --- | --- |
| Dashboard | http://127.0.0.1:8001/ |
| API documentation | http://127.0.0.1:8001/docs |
| Grafana | http://127.0.0.1:3000/ |
| PostgreSQL and Prometheus | Docker network only; no host ports |

The explicit Compose file avoids legacy overrides. `scripts/compose-inputs` prevents automatic loading of a private `.env`. Omit `--profile generate` to leave the simulator stopped. Stop services without deleting volumes:

```powershell
docker compose -f compose.yaml --env-file scripts/compose-inputs --profile generate stop
```

Run only one checkout against these shared volumes at a time. Grafana is a loopback-only anonymous viewer. PostgreSQL remains on version 17.12 and the application reports version 0.1.0.

## Architecture

![CanopyOps ECS AWS deployment architecture: GitHub Actions and OIDC, two-AZ VPC, public ALB and Fargate, isolated PostgreSQL subnets, ECR, Secrets Manager, logging and retained state/KMS](docs/architecture/canopyops-ecs-architecture.png)

[View the full-size diagram](docs/architecture/canopyops-ecs-architecture.png) | [Editable draw.io reference](docs/architecture/canopyops-ecs.drawio)

This diagram represents the verified deployment **before application teardown**. Its retained-resource labels describe the 17 December 2026 teardown checkpoint, not a new live inventory.

Deploy and destroy were separately triggered, approval-gated workflows; their positions in the diagram do not mean destruction ran automatically after deployment.

The deployed topology used a custom VPC across two Availability Zones. Public subnets contained the internet-facing ALB and Fargate tasks with public IPs. Isolated database subnets contained private RDS PostgreSQL. The ALB forwarded traffic on port 8000; application ingress accepted only the ALB security group, and PostgreSQL accepted port 5432 only from the application group. HTTP redirected to HTTPS using the Terraform-created ACM certificate and Route 53 alias.

ECR provided digest-pinned images. API and writer execution roles received separate reader/writer secrets. Bootstrap access was temporary. GitHub Actions used dedicated OIDC roles. S3 stored versioned, KMS-encrypted remote state with native locking and private saved plans. ALB logs used a separate private S3 bucket with SSE-S3 encryption.

Prometheus and Grafana ran locally, outside this AWS deployment. The editable draw.io reference contains separate tabs for the AWS deployment, post-teardown foundations and local monitoring; it is a companion reference, not the source file for the supplied PNG.

## Project structure

```text
app/canopy/                 API, simulator, PostgreSQL storage and dashboard
app/requirements.txt        Hash-locked runtime dependencies
Dockerfile                  Multi-stage image; non-root PostgreSQL application
compose.yaml                Local app, database and monitoring
monitoring/                 Prometheus and Grafana configuration
infra/
  bootstrap/                Retained state bucket and KMS key
  registry/                 Retained ECR, OIDC/CI roles and boundary policies
  modules/                  vpc, security, ecr, database, acm, alb, ecs
  main.tf                   Application module wiring
.github/workflows/          Application CI, Terraform checks, deploy and destroy
.github/actions/            Shared Terraform/OIDC/backend setup
scripts/ci/                 Private plan validation, health and teardown checks
tests/                     Unit tests and synthetic CI policy tests
docs/                      Runbooks, troubleshooting and evidence
```

## Pipelines and approval evidence

| Workflow | What it does | Verified run |
| --- | --- | --- |
| [Application CI](.github/workflows/ci.yml) | Parallel lint and Python 3.12/3.13 unit tests, then main-branch Docker build and SHA-tagged ECR publishing | [#22: success, 17 December](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50069963708) |
| [Terraform checks](.github/workflows/terraform-checks.yml) | Formatting, validation, mocked tests, TFLint and Trivy; approved PR planning is separate | [#21: historical success, 16 December](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/49904062675); [#22: failure, 17 December](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50069963756), see exceptions below |
| [Terraform deploy](.github/workflows/deploy.yml) | Manual trigger, checks, private saved plan, environment approval, apply and HTTPS health checks | [#7: success, 16 December, 2m 17s](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/49917755334) |
| [Terraform destroy](.github/workflows/terraform-destroy.yml) | Typed consent, preparation approval, fresh delete-only plan, second approval, apply and retention/removal checks | [#1: success, 17 December, 15m 4s](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50079828546) |

Application CI and Terraform checks are triggered by repository events; deploy and destroy use `workflow_dispatch`. Publishing is restricted to `main`; PRs do not publish. Saved plans are bound to their commit, workflow run, checksum and two-hour expiry. Raw plans are stored privately in S3, not public GitHub artifacts or comments.

GitHub's approval-history API records one owner approval for deploy #7 and two for destroy #1. These are owner approvals, not independent second-person reviews. See the [deployment approval activity](https://github.com/23faraaz/CanopyOps-ECS/deployments/activity_log?environments_filter=terraform-deploy), [destruction approval activity](https://github.com/23faraaz/CanopyOps-ECS/deployments/activity_log?environments_filter=terraform-destroy) and [pipeline evidence index](docs/pipeline-evidence.md).

The original screenshots below were located in the owner's OneDrive Screenshots folder and copied unchanged into `docs/evidence/`. They show completed demonstration runs, not current infrastructure availability. Separate reviewer/timestamp screenshots remain listed in the [evidence index](docs/pipeline-evidence.md).

### Application CI: lint, Python matrix and ECR publishing

![Application CI #21: successful Python lint, Python 3.12 and 3.13 unit tests, and ECR publishing at commit 56d3df2](docs/evidence/application-ci-21-ecr-publish-success-2026-12-16.png)

### Terraform deployment and HTTPS check

![Terraform deploy #7: checks, saved-plan apply and post-deployment HTTPS check passed in 2m 17s](docs/evidence/terraform-deploy-7-success-2026-12-16.png)

### Terraform destruction

![Terraform destroy #1: preparation, fresh destruction planning and final application destruction all passed in 15m 4s](docs/evidence/terraform-destroy-1-success-2026-12-17.png)

A separate [destroy #2](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50080044365) failed during preparation planning and skipped both apply stages. It is not the successful teardown record.

## Security status and limitations

- RDS was private and encrypted, with TLS-verified database connections, seven-day automated backups and deletion protection before teardown. API and writer credentials were separated; application containers ran non-root with read-only filesystems.
- The state bucket remains versioned, private and default-encrypted with the retained customer-managed KMS key; key rotation is enabled. **Explicit KMS-only write enforcement remains deferred.** Default encryption is not proof that every historical version has been re-encrypted or that every write path enforces KMS headers.
- The [16 December ECR scan capture](docs/evidence/ecr-scan-redacted-2026-12-16.png) reports zero findings for that image and scan time. It is not a current vulnerability guarantee or the same check as Terraform configuration scanning.
- The public ALB (`AWS-0053`) and unrestricted-destination TCP 443 egress (`AWS-0104`) had owner-approved exceptions expiring **17 December 2026**. They are now reported by the gate. The later Terraform checks failure is recorded honestly; the earlier green run is historical. The exceptions have not been renewed, and the scanner/severity gate has not been disabled. See [security decisions](infra/security-review.md).
- These network choices supported the public HTTPS/no-NAT demonstration. HTTPS egress limits the port, not destinations to AWS domains. They require a fresh design/risk review before another deployment. The separately approved destruction workflow did not depend on the application security scan.
- Specific policy simulations, live service operations and teardown checks were exercised. This is not a claim that every IAM permission, rollback scenario, database restore or account-wide resource was tested.

## Verified teardown and retained data

Destroy #1 reviewed **56 delete-only application resource changes**. Preparation stopped the API and changed only approved safeguards. Separate approvals preceded preparation and destruction; the final RDS snapshot was preserved, and application ALB access-log objects/versions were deleted with explicit consent.

The runtime verification summary confirmed no managed application resources remained, the AWS removal checks passed, and the final encrypted RDS snapshot was available. Runtime secrets were absent or scheduled for deletion. State, KMS, ECR, OIDC and foundation CI roles passed retention checks. Historical task-definition revision metadata intentionally remains because `skip_destroy` is enabled.

![Retained encrypted final RDS snapshot, Available and Completed; identifiers redacted](docs/evidence/rds-final-list-redacted-2026-12-17.png)

![Retained ECR repository with immutable tags; registry URI redacted](docs/evidence/ecr-retained-redacted-2026-12-17.png)

The snapshot was created on **17 December 2026 at 15:00 UTC**. It has not been restore-tested. Manual snapshot retention is separate from the original automated-backup retention setting. Retained snapshots, keys, state and images may continue to incur charges. See [teardown evidence](docs/teardown-evidence.md) for the full observations, redacted details view and verification text.

## Runbooks and troubleshooting

- [Terraform roots/modules](infra/README.md), [deployment guide](infra/deployment.md), [CI/CD setup](docs/terraform-cicd.md), [teardown review](docs/teardown-review.md).
- [ALB, DNS and HTTPS troubleshooting](docs/alb-https-troubleshooting.md): incorrect security-group attachment/egress, stale alias, missing listener and curl timeouts.
- [ECS deployment recovery](docs/ecs-deployment-rca.md): bootstrap logging mismatch and deployment health failures, followed by successful redeployment.
- [ECR scan troubleshooting](docs/ecr-scan-troubleshooting.md): package updates and selecting the runnable image manifest.
- [RDS initialization](docs/rds-initialization.md): restricted users, verified TLS and bounded writer checks.
- [Evidence checklist](docs/evidence-checklist.md) and [dated evidence record](docs/canopyops-readme-evidence.md).

Before another rehearsal, review current security findings, approved identities, costs, private inputs and teardown timing. Do not commit secrets, private `.env`/variable files, raw state or saved plans. No additional AWS deployment is needed to finish the documentation: the remaining submission assets are the original pipeline/approval screenshots identified in the evidence index.
