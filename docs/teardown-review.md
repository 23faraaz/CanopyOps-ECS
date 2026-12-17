# Application teardown review

This review changes source only. No AWS credentials, private inputs, real state or saved plans were opened, and no live plan, apply, teardown, commit or push was executed.

The working deployment path is preserved. KMS-only S3 write enforcement remains deferred.

## Changes needed

- Keep the existing two approval gates and fresh post-preparation destroy plan.
- Restrict teardown to the existing application resource blocks. Reject a state bucket or foundational IAM role even if accidentally placed under an allowed module.
- Use a separate field whitelist for each preparation resource. Require zero API tasks, disabled deletion protection, approved log cleanup and a unique final-snapshot name. Unknown settings and task-definition/image changes block preparation.
- Check retained foundations before applying either saved plan. After preparation, require no running/pending standalone tasks before allowing destruction.
- After destruction, check empty managed application state and AWS removal metadata, final snapshot availability/encryption, scheduled runtime-secret deletion, and retained foundations. Permission errors never count as resource absence.
- Add only the read permissions needed for these checks. KMS metadata reads also need an explicit key-policy grant; existing S3-mediated encryption restrictions stay intact.

## Review and run, in order

1. Review these source changes and run required CI. Nothing has been pushed. Separately review fresh **bootstrap** and **registry** plans in your authenticated terminal. Bootstrap should only update the state key policy with metadata-read permission; registry should only add the destroy-role verification policy. Do not accept unrelated changes or replacements. Apply these non-destructive prerequisite changes only after your review. Do not enable KMS-only write enforcement as part of this work.
2. Confirm `TF_STATE_KMS_KEY_ARN`, `TF_DESTROY_ROLE_ARN`, `TF_PLAN_ROLE_ARN` and `APPLICATION_IMAGE_DIGEST` point to the approved key, roles and currently deployed digest. A stale image digest intentionally blocks preparation. Keep `terraform-destroy` protected by required reviewers and a main-only branch rule. Confirm no deploy/other Terraform operation is running; the shared Actions concurrency lock does not protect against local CLI operations.
3. Confirm historical data retention is acceptable and capture remaining live evidence. Choose a teardown window and account for retained snapshot, state, ECR and KMS charges. Ensure standalone writer/bootstrap tasks have finished; the workflow does not silently stop them. Final snapshots are retained; automated backups are configured for deletion. Runtime secrets keep their seven-day recovery window. ALB access-log objects **and versions** will be permanently deleted with consent; archive anything needed first, without publishing raw logs.
4. Start **Terraform destroy** from reviewed `main`. Enter `DESTROY canopyops-ecsv1`. Select `delete_access_logs` only if you consent to losing the application log bucket contents and versions. Missing consent stops the run before AWS setup. This workflow currently requires log-deletion consent; retaining that application bucket would require a separately reviewed alternative, not bypassing the checkbox.
5. Review the preparation summary. Expect only: API desired count to zero; RDS/ALB deletion protection off; the run-specific final snapshot identifier; and application log bucket `force_destroy=true`. No creates, deletes, replacements, image changes or unrelated updates are allowed. Inspect field details privately if needed. **First manual approval** applies that exact saved preparation plan. Foundation checks run first; no-task checks run afterward. Preparation alone does not delete the database or logs.
6. The next job generates a **fresh `-destroy` plan** from the prepared state. Review delete-only application addresses. Exclude bootstrap/registry resources, state bucket/key, ECR, OIDC, foundation CI roles and boundary policies. Review the final snapshot identifier privately. RDS must have `skip_final_snapshot=false`; no raw plan is uploaded to GitHub. Plans are bound to commit, run, checksum and a two-hour expiry.
7. **Second manual approval** applies that exact destruction plan. It rechecks foundations and that no tasks remain. Do not substitute a local `terraform destroy`, bypass review, force-unlock, remove state, or reuse a stale plan.
8. Require the read-only verification step to pass. Capture the successful destruction run and sanitized verification summary, plus final RDS snapshot availability and retained foundations as evidence. If verification fails after Terraform succeeded, do not blindly rerun apply: privately inspect the specific read-only check. If apply partially fails, inventory the remaining resources and generate a fresh reviewed plan. Never treat AccessDenied as proof of deletion.

## Verification scope and limits

AWS checks use identifiers privately from the reviewed destruction plan, not public logs. They check VPC removal (which covers dependent subnets, routes and security groups), RDS and its subnet/parameter groups, ALB/target group, ECS cluster, application IAM roles, ACM certificate, application DNS records, CloudWatch groups and the log bucket. Listeners and inline role/bucket configuration are covered by parent deletion. Runtime secrets may remain scheduled for deletion during their recovery window.

`skip_destroy=true` on ECS task definitions is unchanged: historical revision metadata remains, while the service, tasks, cluster and application roles are removed. An empty application state therefore does **not** mean every historical task-definition revision has been deregistered. Resources created manually outside this application state are outside the saved-plan checks and need separate inventory if suspected.

Foundation checks confirm the retained state bucket has versioning, public-access blocks and default encryption using the approved CMK; the CMK is enabled with rotation; ECR exists with immutable tags; GitHub OIDC retains the STS audience; and the four foundation CI/publishing roles still exist. These are retention checks, not a full audit of every policy attachment, trust-policy field or historical object version.

The dedicated destroy role's existing mutation scope was reviewed in source: application ECS service/cluster, named RDS resources and final snapshot creation, application log bucket/versions, project-tagged network/edge resources, application DNS records, runtime secret containers and three application IAM roles. The retained boundary-policy denial remains unchanged.

Provider implementation review confirmed role destruction calls DeleteRole rather than first stripping the permissions boundary, so the existing boundary-removal denial is retained. [AWS provider source, v6.75.0](https://github.com/hashicorp/terraform-provider-aws/blob/v6.75.0/internal/service/iam/role.go#L460).
