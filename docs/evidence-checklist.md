# Portfolio evidence checklist

Updated: 17 December 2026, after verified application teardown. See the [owner evidence record](canopyops-readme-evidence.md), [pipeline runs and approvals](pipeline-evidence.md) and [teardown evidence](teardown-evidence.md). A reported result, verified run metadata and an attached original screenshot are separate checkpoints.

## 1. Essential portfolio evidence

| Screenshot | What it demonstrates | Current evidence status |
| --- | --- | --- |
| Application working over HTTPS | Successful custom-domain cloud hosting | New screenshot visually confirms `https://tm.canopyops.faraazmo.co.uk`; original file needs adding. The [older embedded dashboard](evidence/canopyops-ecs-https-station-dashboard.webp) hides the scheme. |
| ECS service: desired 1, running 1, pending 0 | Healthy Fargate service at capture time | Visually confirmed in the supplied CLI screenshot: desired/running 1, pending 0; original image file needs adding |
| ECS revision 5 with PRIMARY rollout completed | Successful rolling update to the new task definition | Visually confirmed in the supplied CLI screenshot: PRIMARY COMPLETED, API revision 5; original image file needs adding |
| ALB target group: Healthy on port 8000 | Target registration and health-check success | Owner-recorded; latest screenshot needs attaching |
| RDS private access and encryption settings | Database security configuration | Visually confirmed on 17 December: PostgreSQL available, public access false, encrypted true, deletion protection true, backups seven days; original image file needs adding |
| ECR immutable tags and completed image scan | Tag protection and scan result for the deployed digest | Owner-recorded; attach repository settings and scan result with digest/date |
| Fresh Terraform plan: No changes | Infrastructure/configuration consistency at that checkpoint | Visually confirmed in the final no-change plan screenshot; original sanitized image file needs adding |

The station screenshot shows historical readings from 14 December and offline labels after bounded generation stopped. It does not demonstrate active ingestion. One clean vulnerability scan is a result for that digest and scan time, not a guarantee of future vulnerability freedom.

## 2. CI/CD evidence

| Capture | What to include | Current evidence status |
| --- | --- | --- |
| Successful Application CI | Commit, branch, lint, both Python matrix jobs and ECR publishing result | Visually confirmed: Application CI #21, push to main at 56d3df2, lint + both Python tests + ECR publish green; original file needs adding |
| Successful Terraform checks | All root-matrix jobs and security step results | Deploy #7 screenshot shows all three check jobs completed successfully; original file needs adding |
| Successful Terraform deployment #7 | Checks, plan, approved apply and HTTPS post-deploy job | Visually confirmed: deploy #7 success in 2m 17s, plan/apply/HTTPS check green; original file needs adding |
| Deployment approval history | Approval gate, decision and corresponding workflow/commit | GitHub approval API confirmed one owner approval for deploy #7 and two for destroy #1; linked in pipeline-evidence.md. Original reviewer/timestamp screenshots pending |
| Terraform plan with actual ECS mutations | Sanitized addresses/actions showing task-definition and service changes | Owner record describes revision 4 to 5 changes; capture/attach sanitized plan summary |
| Successful destruction workflow | Preparation approval, delete-only plan, final approval and successful apply | Destroy #1 success visually confirmed on 17 December: all four stages green, commit 44884f7, 15m 4s. Runtime verification summary supplied and recorded; original run image and separate reviewer/timestamp history still need attaching. See [teardown captures](teardown-evidence.md). |

Record the earlier apply exit-code failure separately from the later successful reconciliation. Its cause was not established. A completed task-definition rollout does not prove every provisioning permission or a measured zero-downtime deployment.

## 3. Cloud security evidence

| Capture | What it demonstrates | Current evidence status |
| --- | --- | --- |
| API permissions-boundary simulation | Selected allowed/denied actions under the API identity and boundary | Capture/attach sanitized simulator results, including action and decision |
| Writer permissions-boundary simulation | Selected writer actions remain within the intended scope | Capture/attach sanitized simulator results |
| Task-role denial tests | Specific prohibited operations are denied | Capture action and outcome; distinguish `explicitDeny` from `implicitDeny` rather than labeling every rejection explicit |
| GitHub OIDC trust policy | Correct audience, repository/subject and branch/environment restrictions | Capture/attach sanitized policy and relevant environment restrictions |
| S3 state encryption configuration | State bucket uses the intended customer-managed KMS key | Visually confirmed after teardown on 17 December: aws:kms default encryption using the approved retained state key; all four public-access blocks True. Original image files pending |
| KMS rotation enabled | Rotation is enabled on that state key | Visually confirmed after teardown on 17 December: RotationEnabled True; original image file pending |
| Encrypted CI plan storage | A saved CI plan object uses SSE-KMS and the intended key | Owner record reports encrypted saved plans; capture object encryption metadata only |
| Trivy scan history | Distinguish historical passing checks from the current gate | Checks #21 passed on 16 December; #22 failed on 17 December with public ALB and HTTPS egress findings after the exception deadline. No renewal or gate bypass. See security-review.md and pipeline-evidence.md |
| CloudTrail IAM troubleshooting | A specific authorization failure and its focused permission correction | Owner record describes provider-refresh permission troubleshooting; attach sanitized relevant event fields |

Simulations prove only the tested policies/actions/resources/context; they are not evidence that every live API request was exercised. Show live denial tests separately if performed. The KMS migration record says explicit KMS-only write enforcement was deferred: do not claim it was enabled merely because bucket defaults and saved-plan objects use KMS. ALB log encryption is separately SSE-S3.

## 4. Capture after destruction

| Screenshot | What it demonstrates | Current evidence status |
| --- | --- | --- |
| Successful destruction workflow | Automated teardown completed after approvals | Destroy #1 success visually confirmed; runtime verification summary supplied and recorded. Original run screenshot file pending |
| RDS final snapshot: Available | A retained database snapshot exists | Visually confirmed on 17 December: manual final snapshot Available, progress Completed, Encrypted Yes, created 15:00 UTC. Original images pending; no restore test claimed |
| Empty application resource listing | No managed resources remain in the application Terraform state | Confirmed in supplied runtime summary: no managed application resources and AWS removal checks passed; no raw state published |
| Retained ECR repository | Repository lifecycle is separate from the application | Retention check passed; ECR exists with immutable tags. Redacted repository capture embedded in teardown-evidence.md; individual retained images require a separate image-list capture |
| Retained S3 state bucket and KMS key | Foundation lifecycle is separate from the application | Post-teardown metadata reviewed on 17 December: ECR retained/immutable; state versioning and public-access blocks enabled; approved KMS default encryption; key enabled with rotation. See teardown-evidence.md; original images pending |

An empty application state alone cannot detect unmanaged/orphan AWS resources. Pair it with a scoped live inventory after teardown. Keep the registry and bootstrap states out of application destruction. Final snapshots, retained keys, images and storage may continue billing.

## Saving and publishing evidence

Store available sanitized images in `docs/evidence/` and link them only after the files exist. Use descriptive filenames with capture dates. Keep pre-teardown observations separate from post-teardown verification. Redact credentials, secret values and identifying fields you do not want published; never add private inputs, raw state, raw saved plans or complete sensitive logs.

The [reviewed terminal captures](canopyops-readme-evidence.md#additional-terminal-screenshots-reviewed--16-december-2026) include the service rollout, API image pin, both revision-5 state attributes and final no-change plan. The earlier revision-4 output is retained only as intermediate troubleshooting context.
