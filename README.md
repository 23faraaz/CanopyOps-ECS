# CanopyOps ECS

CanopyOps generates synthetic environmental readings for four woodland stations and displays their current conditions and history. PostgreSQL stores readings and station state. Prometheus collects application metrics and Grafana displays them.

This repository contains the simplified CanopyOps rebuild for the original ECSv1 project brief. The earlier project remains separately in 23faraaz/CanopyOps. The local application works. The ClickOps Fargate deployment reached a healthy ALB target, and the owner confirmed the custom-domain website worked over HTTPS on 8 December 2026. The core Terraform modules and root wiring are now implemented and tested offline. The owner verified the Terraform-managed HTTPS deployment, healthy target, writer/reader access and S3 ALB log delivery on 14 December 2026. Delivery workflow source is implemented; live pipeline runs and three IaC security decisions remain pending.

## Local setup

Requirements: Docker Desktop with its Linux engine, the existing CanopyOps data volumes and the existing secret files outside this repository. Secrets are mounted at runtime; they are not included in the image or source.

From this folder in PowerShell:

```powershell
docker compose -f compose.yaml --env-file scripts/compose-inputs --profile generate up -d --build --wait
```

The explicit Compose file prevents loading an old override. The empty inputs file prevents loading a private `.env`.

| Service | Local access |
| --- | --- |
| Dashboard | http://127.0.0.1:8001/ |
| API docs | http://127.0.0.1:8001/docs |
| Health | http://127.0.0.1:8001/health |
| Database readiness | http://127.0.0.1:8001/health/ready |
| Grafana | http://127.0.0.1:3000/ |
| PostgreSQL and Prometheus | Docker network only; no published host port |

```powershell
curl.exe http://127.0.0.1:8001/health
# {"status":"ok"}
docker compose -f compose.yaml --env-file scripts/compose-inputs --profile generate stop
```

The generator writes directly to PostgreSQL. It can be omitted by leaving out `--profile generate`. Grafana is a local anonymous viewer bound to loopback.

## Data preservation

The Compose configuration requires the existing external volumes and fails if they are absent. It does not initialise a replacement empty database. PostgreSQL remains on version 17.12; the app reports version 0.1.0.

The original and ECS checkouts use the same Compose project name and external database volume. Run Compose from one checkout at a time. Never start both `canopyops-postgres-1` and `canopyops-local-postgres-1`: they use the same data volume. Separate backup archives were deleted at the owner's request. Existing readings remain in the live PostgreSQL volume; the earlier advanced source remains in the original CanopyOps repository and its recovery tags.

## Current local architecture

```mermaid
flowchart LR
  Browser --> API[API and dashboard]
  Generator --> DB[(PostgreSQL)]
  API --> DB
  Prometheus -->|private metrics scrape| API
  Grafana --> Prometheus
```

## Planned AWS architecture

This diagram is the Terraform and automation design target, not proof that those stages are implemented. The current ClickOps deployment and its networking tradeoffs are recorded in the troubleshooting guide below.

```mermaid
flowchart TB
  Browser[Browser HTTPS] --> DNS[Route 53 custom domain]
  subgraph AWS[AWS account / eu-west-2]
    DNS --> ALB
    ACM[Terraform-managed ACM certificate] -->|TLS listener| ALB
    ECR[ECR versioned images] -->|image pull| ECS
    subgraph VPC[Custom VPC]
      subgraph Public[Public subnets / two AZs]
        ALB[Application Load Balancer]
      end
      subgraph Application[Application subnets / networking to be reviewed]
        ECS[ECS cluster / Fargate API service]
      end
      subgraph Data[Private database subnets]
        RDS[(RDS PostgreSQL)]
      end
      ALB -->|health-checked target group| ECS
      ECS --> RDS
    end
    Actions[GitHub Actions / scoped OIDC roles] --> ECR
    Actions -->|reviewed Terraform deployment| VPC
    State[S3 remote state / native locking]
    Actions --> State
  end
```

Prometheus and Grafana remain local during the initial cloud exercise. Cloud monitoring and any additional producer task will be scoped separately; there is no SQS, Redis or separate analytics service in this baseline.

## Project structure

```text
app/canopy/             API, direct generator, PostgreSQL storage, static dashboard
app/requirements.txt   Hash-locked runtime dependencies
monitoring/            Prometheus and Grafana configuration
scripts/compose-inputs Empty explicit Compose inputs
compose.yaml           Local services and existing external volumes
Dockerfile             Multi-stage, non-root PostgreSQL-only image
.dockerignore          Build-context allowlist
README.md              Setup, architecture and acceptance progress
```

The [Terraform source](infra/README.md) contains separate bootstrap, registry and application roots plus focused modules and mock tests. Bootstrap/backend migration and ECR import were verified by the owner; the owner applied and verified the application stack. The old local checkout was removed. Private inputs, state and saved plans must stay out of Git. GitHub workflow setup and successful-run evidence remain a separate stage; removing source files does not remove AWS resources.

## Rebuild order

1. Verify local health, PostgreSQL persistence and the container image.
2. Inventory the earlier AWS deployment and agree its cleanup/ownership before creating resources.
3. Publish a commit-tagged image to ECR.
4. Follow the brief's ClickOps exercise: Fargate, ALB, DNS and ACM HTTPS. Verify the application and tear down the exercise safely.
5. Recreate the reviewed design with Terraform modules. Configure an S3 backend with native locking before managing application infrastructure.
6. Add separate image-publishing, Terraform deployment and manual destroy pipelines using short-lived OIDC credentials. Add credential-free Terraform checks and a reviewed plan stage.
7. Verify the HTTPS deployment, capture evidence, explain the resources and complete teardown.

## ECSv1 acceptance status

| Requirement | Status |
| --- | --- |
| App source, local PostgreSQL, generator and monitoring | Working locally |
| Multi-stage Dockerfile, build-context allowlist, non-root runtime | Implemented and locally verified |
| `/health` route returning status ok | Implemented; verify with the command above |
| Custom VPC, subnets, Fargate, ALB | ClickOps deployed; healthy target verified; successful redeployment screenshot recorded |
| Domain, Terraform-created ACM certificate and HTTPS demo | ClickOps HTTPS evidence captured; new ACM/ALB modules implemented for tm.canopyops.faraazmo.co.uk; owner verified Terraform-managed HTTPS on 14 December 2026 |
| Terraform modules, S3 backend and state locking | Core source implemented; owner verified bootstrap/backend setup and ECR import; application apply and HTTPS verified by the owner |
| Application pipeline publishing to ECR | Lint/test matrix and build/push source implemented; OIDC setup and live run pending |
| Terraform deployment pipeline | Protected saved-plan workflow source implemented; roles/environments and live run pending |
| Manual Terraform destroy pipeline | Two-approval application teardown source implemented; live run pending |
| Plan, validation, lint and security checks | Offline validation/mock tests and Terraform-language lint passed; three unsuppressed IaC findings await review; CI source implemented, live runs pending |
| Final architecture diagram | Proposed above; reconcile with deployment |
| HTTPS browser and successful pipeline screenshots | ClickOps browser and target-health evidence captured; pipeline evidence pending |

## ClickOps demo and troubleshooting

The temporary demo URL is https://canopyops.faraazmo.co.uk/. Availability depends on the rehearsal resources remaining deployed; it is not a permanent hosted service.

The [ALB, DNS and HTTPS troubleshooting record](docs/alb-https-troubleshooting.md) explains the incorrect security-group attachment and egress destination, stale DNS alias, curl timeout and missing HTTPS listener/ingress rule. It records the CLI-confirmed healthy deployment separately from the owner-confirmed working website. HTTP-to-HTTPS redirection is still to be verified. The [ClickOps evidence and corrected deployment RCA](docs/ecs-deployment-rca.md) includes the original dashboard, station-history, target-health and ECS screenshots. The earlier ECS capture retains its rollback-failed warning. A subsequent controlled redeployment shows Success, one running task and one healthy target; the before/after evidence is recorded together. A deliberate rollback test and continuous zero-downtime measurements remain outstanding.

![CanopyOps dashboard over HTTPS with four reporting stations](docs/evidence/https-dashboard-2026-12-08.png)

![Successful ECS redeployment with one running task and one healthy ALB target](docs/evidence/ecs-redeployment-success-2026-12-08.png)

## Why the cloud simulator runs during demos

CanopyOps uses four simulated stations rather than physical sensors. The generator creates temperature, humidity and soil-moisture readings, writes them to PostgreSQL, and the API reads that data for the dashboard. Locally, I can leave the generator running while I work. In AWS, I run it as a separate Fargate task with a fixed number of cycles so it finishes on its own.

This keeps the demo useful without paying for a simulator to run all day when nobody is using it. During a demonstration, fresh readings keep the station cards, averages and history moving. Once the task finishes, PostgreSQL keeps the recorded data. After two minutes without a new reading, the dashboard marks that station offline and excludes it from the current averages. If all four stations are stale, the averages show a dash. That makes it clear when the data was last updated instead of presenting old measurements as live conditions.

There is a tradeoff: I need to start a new bounded generator task when I want another live demonstration. An always-on deployment would need a continuously managed producer and monitoring for stalled ingestion. For this portfolio exercise, short runs are enough to demonstrate the data flow, database permissions and deployed application.

Stopping the generator saves its Fargate compute and public-IP usage, and limits new database writes and log volume. Simply increasing the delay between readings does not reduce the allocated Fargate CPU and memory charge while the task is running. A longer interval can reduce database activity, but the API, RDS and ALB still incur their own charges until they are stopped or removed. I therefore treat generator limits and full infrastructure teardown as separate cost controls.

Reader and writer access also stay separate. The generator receives the writer password from Secrets Manager and can insert readings and update station state. The API receives only the reader password and can display data without permission to change it. Administrator credentials are reserved for the separate initialization task. PostgreSQL stays private, database connections verify TLS certificates and hostnames, and the application port accepts traffic only from the ALB security group. Those controls remain necessary even when a demonstration runs for only a few minutes.

## RDS preparation

See [private RDS initialization](docs/rds-initialization.md) for the bundled CA, guarded bootstrap command, restricted roles and separate ECS secret access. Cloud database creation, schema initialization and the finite writer task exited successfully; API readiness logs returned 200. The guide also records the scope and limits of the isolated local tests.

## ECR publishing and scan evidence

The manual ECR publishing checkpoint is complete. Release `944755a57221` was pushed to `canopyops-ecsv1/api`; its runnable image passed the native ECR scan on 7 December 2026 at 15:46:23 UTC, with zero findings in every displayed severity category.

See the [troubleshooting record and original scan screenshot](docs/ecr-scan-troubleshooting.md) for the initial OpenSSL/BusyBox findings, package updates, manifest selection and exact patched digest. This records manual publishing; the automated application pipeline remains pending.

## Evidence to capture

- Local container health, app dashboard and PostgreSQL persistence.
- Prometheus API target up and Grafana metrics. Include the time range and what is being demonstrated.
- ClickOps application in the browser with the HTTPS hostname visible.
- Successful image, deployment, plan/check and destroy pipeline runs for the final commit.
- Terraform-managed HTTPS application and final cleanup verification.

Do not include credentials, secret values, private variable files, Terraform state or raw saved plans in screenshots or commits.

## Verified local baseline

On 7 December 2026, the source reset preserved 303,748 readings and four station states exactly during the configuration switch. The generator was then resumed. Dashboard, docs, readiness and Grafana health returned HTTP 200; Prometheus reported a healthy API target. The running API uses a non-root PostgreSQL-only image. This is local evidence, not proof of a completed AWS deployment, image security certification or database restore rehearsal.

## Terraform deployment checkpoint

See [the module/root guide](infra/README.md), [reviewed deployment runbook](infra/deployment.md) and [pending security decisions](infra/security-review.md). The complete first-deployment configuration should keep the API at zero tasks and provision only a definition for the one-off initializer. No tasks are started by offline checks. Fresh image scan results, scoped IAM, costs and a supervised teardown deadline must be reviewed before apply. Runtime secret values and SQL initialization are separate owner-controlled steps. No CI/CD pipeline or zero-downtime claim follows from these source checks.


See [Terraform CI/CD setup](docs/terraform-cicd.md) for required GitHub environments, scoped OIDC roles, branch checks and private saved-plan storage. Workflows are not live proof until their runs succeed.
