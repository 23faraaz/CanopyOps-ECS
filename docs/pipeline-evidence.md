# Pipeline and approval evidence

GitHub Actions run metadata and approval-history API responses were read on 17 December 2026. No AWS credentials were used and no workflow was dispatched during this documentation review. Original screenshots already shown in the conversation were visually reviewed, but not all image files are accessible locally.

Update, 23 December 2026: the three original success screenshots were found in the owner's OneDrive Screenshots folder, visually checked and copied unchanged into `docs/evidence/`. They are embedded below. No pipeline run was recreated or dispatched to produce this evidence.

## Saved original pipeline screenshots

### Application CI #21

![Application CI #21 with Python lint, both Python versions and ECR publishing green](evidence/application-ci-21-ecr-publish-success-2026-12-16.png)

This is the successful 16 December run at commit `56d3df2`, lasting 50 seconds. Original source: `Screenshot 2026-12-16 235607.png`.

### Terraform deploy #7

![Terraform deploy #7 with saved-plan application and post-deploy HTTPS health check green](evidence/terraform-deploy-7-success-2026-12-16.png)

This is the successful 16 December run at commit `56d3df2`, lasting 2m 17s. Original source: `Screenshot 2026-12-16 235517.png`. The PR-only review-plan job is skipped as expected for this manual deployment; the deployment's own plan, apply and health check passed.

### Terraform destroy #1

![Terraform destroy #1 with all four stages green](evidence/terraform-destroy-1-success-2026-12-17.png)

This is the successful 17 December run at commit `44884f7`, lasting 15m 4s. Original source: `Screenshot 2026-12-17 150437.png`. The overview confirms successful jobs; the separate approval API records and supplied verification summary provide the additional review/removal evidence.

## Direct run links

| Run | Commit | Result | Evidence |
| --- | --- | --- | --- |
| [Application CI #21](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/49904062530) | 56d3df2 | Success, 16 December | Owner screenshot shows lint, both Python versions and ECR publishing green |
| [Application CI #22](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50069963708) | 44884f7 | Success, 17 December | Latest reviewed application CI run for the teardown source commit |
| [Terraform checks #21](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/49904062675) | 56d3df2 | Success, 16 December | Historical passing Terraform checks; not a claim of a currently green security gate |
| [Terraform checks #22](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50069963756) | 44884f7 | Failure, 17 December | The owner supplied AWS-0053 and AWS-0104 findings; their time-limited exceptions expire on 17 December |
| [Terraform deploy #7](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/49917755334) | 56d3df2 | Success, 16 December | Checks, saved plan, approved apply and post-deployment HTTPS health job passed; screenshot duration 2m 17s |
| [Terraform destroy #1](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50079828546) | 44884f7 | Success, 17 December | Four stages green; screenshot duration 15m 4s; runtime removal/snapshot/foundation summary supplied |
| [Terraform destroy #2](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50080044365) | 44884f7 | Failure, 17 December | Preparation planning failed; preparation apply and both destruction jobs skipped. Job metadata does not establish the underlying cause. |

The runs are deliberately identified by number and commit. Successful run #1 and failed run #2 are separate records. A green historical run does not erase later failures.

## Approvals

GitHub's run approval-history API returned:

| Run | Environment | Recorded decision | Reviewer | Entries |
| --- | --- | --- | --- | ---: |
| Deploy #7 | terraform-deploy | approved | 23faraaz | 1 |
| Destroy #1 | terraform-destroy | approved | 23faraaz | 2 |

These were project-owner approvals, not independent peer reviews. The returned approval records did not include approval timestamps; no timestamp is inferred from the environment creation/update fields. For a visual reviewer/timestamp capture, open the run's deployment review details or the [deploy](https://github.com/23faraaz/CanopyOps-ECS/deployments/activity_log?environments_filter=terraform-deploy) / [destroy](https://github.com/23faraaz/CanopyOps-ECS/deployments/activity_log?environments_filter=terraform-destroy) environment activity pages.

## Original screenshots still to save

Save the original captures below into `docs/evidence/`. These are suggested names, not links to nonexistent files. Do not generate or reconstruct workflow screens as proof.

- `terraform-checks-21-success-2026-12-16.png`: the historical passing checks matrix, dated and labeled as historical.
- `terraform-deploy-7-approval.png`: reviewer, environment and decision, with timestamp if actually visible.
- `terraform-destroy-1-second-approval.png`: the reviewed screen showing preparation passed and the final apply waiting.
- `terraform-destroy-1-approvals.png`: the two approval decisions/history.
- `terraform-destroy-1-verification.png`: the supplied Teardown verification summary.
- `terraform-https-dashboard-2026-12-16.png`: the reviewed later browser capture explicitly showing the tm hostname and HTTPS.

Once the original files are available, redact identifiers as needed and add image embeds. The README currently embeds only files that exist. Approval evidence is also recorded as API metadata above, rather than inferred from a job named Approve.

## Publication checks

Keep screenshots tied to the correct run and commit. Preserve job conclusions, relevant dates, settings and health results. Mask credential material and identifiers selected for redaction. Never publish raw Terraform state, saved plans, private inputs, complete container definitions or secret values. Redacted image-editor copies in the teardown record are explicitly labeled as edited publication copies; retain originals separately.
