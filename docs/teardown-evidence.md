# Teardown evidence

Update, 23 December 2026: the original successful run screenshot was located and saved unchanged. This resolves earlier notes below about the success image being unavailable; other pending captures are separate.

![Terraform destroy #1 succeeded with all four stages green, commit 44884f7, total duration 15m 4s](evidence/terraform-destroy-1-success-2026-12-17.png)

Original source: `Screenshot 2026-12-17 150437.png` from the owner's OneDrive Screenshots folder. See [all three saved pipeline success captures](pipeline-evidence.md#saved-original-pipeline-screenshots).

## Terraform destroy #1: second approval gate

Screenshot supplied and visually reviewed on 17 December 2026. It shows:

- Workflow `Terraform destroy #1`, manually triggered on `main`, commit `44884f7`.
- `Plan removal of deletion protection`: green, 34 seconds.
- `Approve teardown preparation`: green, 1 minute 59 seconds.
- `Plan application destruction`: green, 40 seconds.
- `Approve and destroy application`: waiting for review in `terraform-destroy`.
- A sanitized preparation summary lists resource addresses/actions; the visible ALB row is an update.

This demonstrates that the preparation stage completed and that a fresh destruction-plan job passed before the second approval gate. It does not prove final destruction, snapshot availability, foundation retention, or the full contents of the destruction plan. The waiting screen is not evidence that the second approval was granted. Capture approval history separately for the reviewer and timestamp.

The inline screenshot was reviewed in the conversation. Its original image file was not found in Downloads, so no image embed is claimed. Save the original under `docs/evidence/terraform-destroy-1-second-approval.png` before adding an image link; do not recreate a screenshot as evidence.

## Terraform destroy #1: successful completion

A later screenshot supplied on 17 December 2026 shows the same run and commit `44884f7` with overall **Success**, total duration **15 minutes 4 seconds**, and all four jobs green. The final `Approve and destroy application` stage completed in **8 minutes 27 seconds**.

This supersedes the waiting status for the run while retaining the earlier screenshot as evidence of the second approval gate. The final job includes the teardown verification code, but its detailed summary and separate snapshot/foundation captures still need attaching. The overview alone does not show individual snapshot settings or approval reviewer/timestamp. The inline image was visually reviewed; its original file still needs saving as `docs/evidence/terraform-destroy-1-success.png` for embedding.

## Remaining captures, in order

| When | Capture | Preserve visible |
| --- | --- | --- |
| Before final approval | Sanitized destruction-plan job summary | Commit, application resource addresses, delete-only actions; no bootstrap/registry resources |
| At final approval | GitHub environment approval history | Workflow, environment, reviewer, decision and timestamp |
| Completed: original image file pending | Full destroy workflow summary | Destroy #1: all four stages green, commit 44884f7, 15m 4s |
| After successful completion | Final apply verification summary | Empty managed application state, live removal checks, final snapshot and foundation retention results |
| After successful completion | RDS manual final snapshot | Available, encrypted, creation time matching this teardown; snapshot name may be redacted |
| After successful completion | Retained ECR settings | Repository exists, immutable tags; optionally confirm image retention |
| After successful completion | Retained S3 state/KMS settings | Versioning, public access blocked, KMS default encryption, enabled key and rotation |
| After successful completion | Retained GitHub OIDC and foundation roles | STS audience and existence of publishing/plan/deploy/destroy roles; redact account and resource identifiers |

Keep raw plans, state JSON, secret values, credential material and raw ALB access logs out of public evidence. Resource identifiers can be redacted while preserving status, dates and configuration fields. Historical task-definition metadata and runtime-secret recovery windows are intentional; do not label them as unexpected teardown failures. A final snapshot is retention evidence, not a tested restore.

Do not restart a workflow or rerun an apply merely to take a screenshot. If the saved plan expires before approval, stop and generate a fresh reviewed plan using the documented recovery process.

## Final RDS snapshot - 17 December 2026

Two owner-supplied screenshots were visually reviewed. The details view shows an Available manual PostgreSQL 17.12 final snapshot, created 17 December 2026 at 15:00 UTC. The Manual snapshots list explicitly shows Encrypted: Yes and progress Completed. The run-specific snapshot suffix matches destruction run 50079828546, attempt 1. Allocated database storage is 20 GiB and the displayed full snapshot size is 3.1 GiB; neither is a calculated billable-storage charge.

This confirms an encrypted final snapshot was retained after teardown. It does not prove a restore was tested. The source database backup-retention field is not a seven-day expiry for this retained manual snapshot. Original image files are still needed before repository embedding; redact account, snapshot ARN/name, VPC and KMS identifiers while preserving status, encryption and creation time.

## Redacted publication copies

The built-in image editor was used to mask identifiers in the three supplied captures. These are edited publication copies, not raw originals; keep the originals separately. Edit brief: cover account/URI, ARN, snapshot, VPC and KMS identifiers where present; preserve the visible evidence fields. The outputs were visually checked against the supplied screenshots for the reported status, encryption, dates and tag settings.

![Retained ECR repository with Immutable tags and AES-256 encryption; URI redacted](evidence/ecr-retained-redacted-2026-12-17.png)

![Available manual final RDS snapshot created 17 December 2026 at 15:00 UTC; identifiers redacted](evidence/rds-final-details-redacted-2026-12-17.png)

![Final snapshot list showing Available, Completed and Encrypted Yes; identifiers redacted](evidence/rds-final-list-redacted-2026-12-17.png)

The ECR screenshot confirms repository retention and immutable tags, but it does not show the image list or scan findings. Those need separate captures if required.

## Retained foundation CLI captures - 17 December 2026

Five owner-supplied terminal screenshots were visually reviewed after the successful destruction run. No live AWS commands were run by the assistant.

| Capture | Observed result | Scope |
| --- | --- | --- |
| KMS DescribeKey, using the repository's TF_STATE_KMS_KEY_ARN variable | Enabled True; Manager CUSTOMER; Status Enabled | The configured state key remains enabled and customer-managed; this is not a key-policy audit |
| KMS GetKeyRotationStatus | RotationEnabled True | Rotation remains enabled on the selected key |
| IAM ListOpenIDConnectProviders filtered for GitHub | GitHub Actions OIDC provider ARN returned | Provider existence only; audience and trust restrictions are not displayed |
| ECR DescribeRepositories | Application repository exists; TagMutability IMMUTABLE | Repository retention and immutable tags; image contents/scan results are not displayed |
| S3 GetBucketVersioning | Status Enabled | State bucket exists with versioning; encryption and public-access blocks are not displayed |

Original image files have not been supplied as accessible local files, so these captures are recorded observations rather than embedded assets. Redact the account ID in the OIDC ARN and the state-bucket command before publication. The KMS captures do not display the actual key ARN value. Remaining captures: state bucket encryption/public-access blocks, foundation CI role existence, OIDC audience if required, and the detailed teardown-verification summary. No restore test or exhaustive IAM validation is claimed.

## State encryption, public-access protection and retained roles - 17 December 2026

Three additional owner-supplied screenshots were visually reviewed after teardown:

- S3 GetBucketEncryption shows SSEAlgorithm aws:kms, the previously approved retained state CMK, and BucketKeyEnabled False. This confirms default bucket encryption configuration; it does not establish encryption of every historical object version or explicit KMS-only write enforcement. The response also lists SSE-C as a blocked encryption type.
- S3 GetPublicAccessBlock shows BlockPublicAcls, BlockPublicPolicy, IgnorePublicAcls and RestrictPublicBuckets all True.
- IAM ListRoles filtered for the project prefix returns the four retained roles: publishing, Terraform deploy, Terraform destroy and Terraform plan. This is existence evidence, not exhaustive trust/policy/authorization verification.

The state-bucket command and KMS ARN contain account/resource identifiers and need redaction before public embedding. The public-access-block table and role-name results display no secret values. Original screenshot files remain needed for embedding. These captures complete the requested metadata observations for retained foundations; the detailed workflow Teardown verification summary and original evidence assets still need attaching.

## Sanitized reviewed destruction plan

The owner supplied the runtime-generated reviewed destroy-plan summary for commit 44884f76318e48bd46e63d3cdc8bee5cfe1dfdfd. It lists 56 resources, all with action delete:

| Application module | Delete actions |
| --- | ---: |
| ACM | 3 |
| ALB and access logs | 12 |
| Database and runtime secret containers | 7 |
| ECS and application IAM roles/policies | 10 |
| Security groups/rules | 10 |
| VPC and dependent network resources | 14 |
| Total | 56 |

The listed scope excludes the retained state bucket, state KMS key, ECR repository, shared GitHub OIDC provider, foundational CI/publishing roles and boundary policies. Application DNS/ACM records, logs, database, runtime secret containers, ECS service and network are in scope. Task-definition delete actions describe Terraform management removal; existing skip_destroy retains revision metadata.

This sanitized address/action summary is plan-review evidence. It does not by itself establish successful execution, individual snapshot safeguards or post-destroy resource absence. The successful run screenshot and separate snapshot/foundation captures provide complementary evidence. The detailed Teardown verification section remains to be captured; it is distinct from Reviewed destroy plan. The two-hour approval expiry applied at approval time and is not an instruction to rerun this already completed workflow.

## Final runtime verification summary confirmed

The owner supplied the Teardown verification summary from the successful destruction run:

> Application state has no managed resources; AWS removal checks passed. The final encrypted RDS snapshot is available. Runtime secrets are absent or scheduled for deletion. State bucket, KMS key, ECR, OIDC provider and CI roles passed retention checks. Task-definition revision metadata is intentionally retained (`skip_destroy`).

This completes the runtime verification evidence for the application teardown at that checkpoint. It covers the managed application stack and the specific AWS removal/retention checks implemented by the workflow, not an account-wide audit or exhaustive IAM permission test. Scheduled secret deletion and retained task-definition metadata are intentional. The retained snapshot has not been restore-tested. KMS-only write enforcement remains deferred. Keep this record with the successful run screenshot and the separate snapshot/foundation captures.

## Publication status

The final verification summary above supersedes earlier pending-checkpoint notes. Successful run and approval-history links are in [pipeline evidence](pipeline-evidence.md). Available redacted snapshot and repository copies are embedded above; original pipeline/approval captures still need adding. The README accurately labels the application as torn down. KMS-only write enforcement remains deferred, and the expired network exceptions were not extended.
