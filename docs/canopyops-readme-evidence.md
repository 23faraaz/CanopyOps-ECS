# CanopyOps ECS — README evidence record

**Verification date:** 16 December 2026
**Repository:** 23faraaz/CanopyOps-ECS
**Environment:** AWS eu-west-2, Terraform-managed ECS Fargate
**The original 16 December checkpoint was before teardown. Later sections record the successful 17 December teardown and retained foundations.**

## Evidence files available in this checkout

The owner supplied this record on 16 December 2026. The Markdown lists original screenshot filenames; it does not embed those images. The dashboard image below is included and was visually checked. Other screenshot files listed in this record were not available in Downloads or the attachment folder when this documentation was added, so their filenames are retained as a collection checklist rather than broken image links. Infrastructure/pipeline results below are owner-recorded observations unless specifically marked as visually reviewed. Additional terminal screenshots were later supplied in chat and reviewed below; their original image files are still needed for repository embeds.

![CanopyOps station dashboard showing retained readings and four offline synthetic stations](evidence/canopyops-ecs-https-station-dashboard.webp)

The displayed readings date from 14 December. Offline labels indicate stale telemetry after the bounded writer stopped; they do not demonstrate failed web serving. The custom hostname is visible, but this browser capture hides the URL scheme. Keep a separate screenshot with `https://` visible for the HTTPS acceptance evidence. This capture does not prove live ingestion.

## Verified infrastructure evidence

| Check | Observed result | Suggested repository evidence filename | Original screenshot in saved files |
| --- | --- | --- | --- |
| HTTPS application | Custom-domain dashboard loads and displays four stations and historical readings. Stations are offline because the displayed readings are stale; this is not evidence of live ingestion. | canopyops-ecs-https-station-dashboard.webp | image(20261216-224115).webp |
| ECS service and rolling update | ACTIVE; desired 1, running 1, pending 0; PRIMARY deployment COMPLETED; API revision 5. | canopyops-ecs-rolling-deployment.png | image(20261216-224929).png |
| ALB target health | Healthy target on TCP port 8000. | canopyops-alb-healthy-target.png | image(20261216-232433).png |
| RDS security | PostgreSQL available; public access false; storage encryption true; deletion protection true; backup retention 7 days. | canopyops-rds-security-controls.png | image(20261216-232632).png |
| ECR repository | Immutable tags; scan-on-push true; AES256 encryption. | canopyops-ecr-immutable-registry.png | image(20261216-232712).png |
| ECR image vulnerability scan | Scan status COMPLETE; findings map empty, for the newly deployed digest. No findings reported at scan time. | canopyops-ecr-vulnerability-scan.png | image(20261216-232808).png |
| Terraform consistency | Fresh plan with the deployed digest returned “No changes. Your infrastructure matches the configuration.” | canopyops-terraform-no-drift.png | image(20261216-233024).png |

## Deployment and CI/CD evidence

- Application CI and Terraform checks on main passed following PR #5 (commit 56d3df2): screenshot image(20261216-210350).webp.
- Terraform deploy #4 passed end-to-end in 1m 52s, including checks, planning, approved apply and HTTPS health checks: screenshot image(20261216-214736).webp.
- A controlled change replaced API and writer task definition revisions 4 with 5 and updated the ECS API service to revision 5. The live rollout completed and the new image was confirmed in the API task definition. Terraform initially returned exit code 1 after performing these changes; the original failure cause was not established.
- Fresh Terraform deploy #7 succeeded in 2m 17s, including saved-plan approval/apply and post-deployment HTTPS checks: screenshot image(20261216-221548).webp. The subsequent local no-change plan confirms reconciliation.
- CI/CD troubleshooting: switched Trivy from Docker Hub to official GHCR distribution with identical verified image digest; cleared stale Docker Hub credentials before application image build. Both workflows subsequently passed on main. CloudTrail identified missing scoped provider refresh permissions earlier in testing.

## README-ready wording

CanopyOps was deployed to AWS ECS Fargate using reusable Terraform modules, a public HTTPS Application Load Balancer and a private, encrypted RDS PostgreSQL database. The application was verified with one running ECS task, a completed rolling deployment to task revision 5 and a healthy ALB target. RDS deletion protection and seven-day automated backup retention were enabled. The ECR repository used immutable image tags, scan-on-push and AES-256 encryption; the deployed image's completed scan reported no findings at the time of verification.

GitHub Actions implemented automated linting, tests, Terraform validation and security scanning, OIDC authentication, approval-gated deployments and checksum-verified encrypted saved plans. A live deployment updated ECS task definitions and the running service; a subsequent successful reconciliation run passed HTTPS health checks. A fresh Terraform plan confirmed the actual infrastructure matched the configuration.

## Before publishing

- Use the suggested filenames in the repository evidence directory after copying and redacting the original screenshots. These filenames are recommendations, not already-created repository files.
- Redact AWS account IDs, internal resource IDs, secret ARNs and any credential information. The no-drift screenshot contains many resource identifiers.
- Do not claim active station ingestion from the dashboard screenshot, continuous vulnerability freedom from a single clean scan, or that all infrastructure mutation permissions were tested merely by updating ECS.
- Destruction workflow and final RDS snapshot/retained-foundation verification are still pending at this checkpoint.
- KMS-only explicit write enforcement was deferred; do not claim it was enabled. Existing customer-managed encryption for Terraform state and CI plans is distinct from explicit enforcement.



## Complete evidence checklist

The [portfolio evidence checklist](evidence-checklist.md) lists essential application, CI/CD, security and post-destruction evidence with its current capture status. Pending items are not represented as completed checks.

## Additional terminal screenshots reviewed — 16 December 2026

The owner supplied these five captures directly in the conversation. They were visually reviewed; no live AWS commands, raw state files or private inputs were accessed to prepare this record. Original image files were not found in Downloads or the attachment directory, so this section records observations without fabricated image files or broken links.

| Capture | Visible result | Evidence interpretation |
| --- | --- | --- |
| ECS describe-services | Desired 1; running 1; pending 0; API task definition revision 5; PRIMARY rollout COMPLETED; steady-state/completed events | Confirms the service rollout reached revision 5 with the intended task count at capture time |
| Earlier Terraform root outputs | API/writer revisions 4; earlier digest prefix `sha256:78f986…` | Intermediate output snapshot, not the final deployment proof |
| ECS describe-task-definition for API revision 5 | API image uses an immutable digest beginning `sha256:b5e90a…` | Confirms revision 5's task-definition image reference; this command alone is not a running-container image inspection |
| Selected Terraform task-definition metadata | API revision 5; writer revision 5 | Confirms both tracked task-definition resources recorded revision 5 in the later metadata capture |
| Fresh Terraform plan | `No changes. Your infrastructure matches the configuration.` | Confirms consistency for the configuration, inputs and backend used in that final plan |

The revision-4 root outputs and revision-5 observations belong to different checkpoints. Retain the older output only as troubleshooting context; do not present it as the final deployment state or infer a current mismatch from it. The supplied record describes an earlier apply failure followed by a successful reconciliation; these screenshots do not establish the original failure's cause.

Suggested filenames when the actual sanitized files are available:

- `ecs-service-revision-5-completed-2026-12-16.png`
- `terraform-intermediate-revision-4-output-2026-12-16.png`
- `ecs-api-revision-5-image-digest-2026-12-16.png`
- `terraform-task-revisions-5-2026-12-16.png`
- `terraform-no-changes-2026-12-16.png`

Before embedding the terminal captures, redact account/resource identifiers according to the publication checklist. Keep the no-change message and relevant revision/count fields visible. No state JSON, secret values, container definitions or private input files need publishing.

## HTTPS and successful pipeline screenshots reviewed — 16 December 2026

Three further screenshots were supplied directly in the conversation and visually reviewed:

| Capture | Observed result | Scope |
| --- | --- | --- |
| HTTPS browser dashboard | Address bar explicitly displays `https://tm.canopyops.faraazmo.co.uk`; four station cards and retained readings render | Meets the visible HTTPS hostname capture requirement. Offline station labels still indicate stale readings after the bounded generator stopped. |
| Terraform deploy #7 | Success, 2m 17s, main, commit `56d3df2`; three checks completed; plan, saved-plan apply and Post-deploy HTTPS check all green | Confirms the deployment workflow completed, including its HTTP health gate. The PR-only review-plan job is skipped as expected for workflow_dispatch. |
| Application CI #21 | Push-triggered main run after PR #5, commit `56d3df2`; Success in 50s; lint, Python 3.12/3.13 tests and Build and push to ECR all green | Confirms publishing actually ran successfully rather than being skipped on a PR. |

The deploy summary shows a successful job named Approve and apply saved deployment plan. Capture the separate reviewer/approval history if evidence of who approved and when is required; the job name alone does not establish that history. The checks matrix proves those jobs passed, while detailed Trivy results remain a separate security evidence item.

The new HTTPS capture resolves the earlier browser-scheme visibility gap. The repository's currently embedded WebP is the older capture with the scheme hidden. These newer originals still need to be saved under docs/evidence before they can replace or supplement that embed.

Suggested names for the original files:

- `https-dashboard-visible-scheme-2026-12-16.png`
- `terraform-deploy-7-success-2026-12-16.png`
- `application-ci-21-ecr-publish-success-2026-12-16.png`

## RDS security screenshot reviewed — 17 December 2026

The supplied describe-db-instances screenshot shows Engine=postgres, Status=available, PublicAccess=False, Encrypted=True, DeletionProtection=True and BackupRetentionDays=7 for canopyops-ecsv1-postgres. This visually confirms the intended private/encrypted database settings at capture time. Backup retention is configured; the screenshot does not demonstrate a completed restore or final snapshot. The original image file is still needed for a repository embed.
## Terraform destroy #1 approval checkpoint - 17 December 2026

The supplied GitHub Actions screenshot shows manually triggered Terraform destroy #1 on main at commit 44884f7. Preparation planning, approved preparation apply and fresh application destruction planning are green. The final destruction job is waiting for the terraform-destroy environment review. This is evidence of the staged approval flow, not completed teardown. See [teardown evidence](teardown-evidence.md) for exact observations and remaining captures. The inline original still needs saving before it can be embedded; no missing image file is represented as present.

## Terraform destroy #1 completed - 17 December 2026

A later screenshot confirms the same main-branch run at commit 44884f7 succeeded in 15m 4s. All four stages are green; the final application-destruction stage completed in 8m 27s. This supersedes the earlier waiting checkpoint. Detailed verification, approval-history, final-snapshot and retained-foundation screenshots remain separate evidence captures. The inline screenshot was reviewed; the original image file has not been embedded. No new AWS operation, commit or push was performed while recording this result.

## Final publication review - 17 December 2026

The README now reflects the successful deployment and completed teardown, rather than treating infrastructure removal as pending. Real Actions run links and GitHub approval API observations are in [pipeline evidence](pipeline-evidence.md). Application CI #22 and destroy #1 passed at 44884f7; historical deploy #7 and Terraform checks #21 passed at 56d3df2. Terraform checks #22 failed on 17 December with the two expiring network exceptions reported again. No current green security claim, exception renewal, database restore test, exhaustive IAM validation or KMS-only write enforcement is inferred.

The available redacted image files are linked in the README and teardown record. Original pipeline/approval images still require saving from the reviewed captures, as listed in pipeline-evidence.md. The project owner will supply the final architecture diagram. No screenshot is generated to stand in for missing run evidence.
