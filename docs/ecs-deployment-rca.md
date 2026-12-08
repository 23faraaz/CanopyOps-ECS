# ClickOps evidence and deployment root-cause analysis

Date: 8 December 2026. Region: eu-west-2. These original screenshots show the application after connectivity repairs. The failed rollout remains visible and is not presented as a successful rollback test.

## Application evidence

The browser capture shows `https://canopyops.faraazmo.co.uk/`, four reporting stations, populated averages and incident counts. The supporting capture shows synthetic station readings and stored temperature history.

![HTTPS dashboard with four reporting stations and populated averages](evidence/https-dashboard-2026-12-08.png)

![Individual station readings, timestamps, warning status and historical temperature trend](evidence/station-history-2026-12-08.png)

## Infrastructure evidence

The target-group capture shows one healthy IP target on HTTP port 8000. The ECS capture shows one running task, zero pending tasks, a healthy target, CPU/memory metrics and a red "Rollback failed" deployment status. That warning has deliberately been preserved.

![ALB target group with one healthy registered target](evidence/alb-healthy-target-2026-12-08.png)

![ECS service with a healthy task and target but a rollback-failed warning](evidence/ecs-healthy-task-rollback-warning-2026-12-08.png)

These initial captures are the before-state. The later successful redeployment is recorded below. Neither capture proves zero downtime or high availability. One task and Single-AZ RDS remain deliberate demo constraints. [The earlier troubleshooting record](alb-https-troubleshooting.md) contains the networking and HTTPS diagnostic sequence.

## Root causes and corrections

### Bootstrap startup: logging configuration mismatch

The bootstrap definition referenced `/ecs/canopyops-ecsv1-bootstrap`. The existing log group was `/ecs/canopyops-ecsv1`, and the execution role permitted stream creation only under that intended group's `bootstrap/*` streams. ECS therefore received `logs:CreateLogStream` AccessDenied before starting the application process.

The correction was to save the intended log-group name in a new task-definition revision and use that revision. We kept IAM scoped to the intended group. The subsequent database-creation and schema-initialization tasks exited with code 0. This was a separate standalone-task startup failure; it was not established as the trigger for the API service's deployment circuit breaker.

### API rollout: ALB-to-task connectivity

CLI output established two concrete security-group mistakes: the intended ALB group's outbound TCP 8000 destination referenced itself, and the ALB was actually attached to the VPC's default group rather than the group trusted by the application. We corrected the outbound destination and the ALB attachment.

Local container readiness returned HTTP 200 and Uvicorn listened on `0.0.0.0:8000`. Target-group settings were HTTP, traffic port 8000, `/health/ready`, success 200. The task ENI had the correct application group, and the subnet ACL allowed traffic in both directions. After the group corrections, supplied CLI output showed one healthy target and a completed service deployment.

There was no evidence that startup exceeded the 60-second grace period or that the application used the wrong listening port. We did not increase timeouts, broaden application ingress or change working ACLs to mask the issue.

### Rollback: establish a completed deployment baseline

The screenshot records "Rollback failed". The supplied RCA reports "No rollback candidate was found". AWS rollback requires a previous service deployment in `COMPLETED` state. An initial failed rollout can lack that candidate, but task-definition revision `:1` alone does not establish why rollback failed. Multiple service deployments can use the same task-definition revision.

Creating revision `:2` does not by itself create a rollback baseline. A deployment must actually finish successfully. Earlier CLI output reported `COMPLETED` while the later console screenshot retained a rollback warning; the follow-up controlled redeployment and success capture below record the later outcome without removing the original warning. [AWS circuit-breaker behavior](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-circuit-breaker.html)

The service became healthy after configuration repairs. This is not evidence of a successful automatic rollback or unassisted self-recovery.

## Controlled redeployment rehearsal â€” not yet passed

### Recorded redeployment outcome

The user started one forced rolling deployment of the existing `canopyops-ecsv1-api:1` definition. Its new PRIMARY deployment ID was `ecs-svc/1896078708707103703`; the previous deployment `ecs-svc/0399371412085617958` was reported as `COMPLETED`. Both used the same saved definition and digest. A new task-definition revision was not required.

The subsequent console screenshot shows:

| Check | Captured result |
| --- | --- |
| Service status | Active |
| Deployment status | Success |
| Desired tasks | 1 |
| Running / pending tasks | 1 / 0 |
| ALB targets healthy / unhealthy | 1 / 0 |
| Task definition | `canopyops-ecsv1-api:1` |

![Successful ECS redeployment with one running task, zero pending tasks and one healthy ALB target](evidence/ecs-redeployment-success-2026-12-08.png)

This records the owner-confirmed successful redeployment and its console evidence. The final `describe-services` output for the new deployment ID and a fresh post-deployment HTTPS readiness response have not been supplied. No continuous request measurements or deliberate failed-release rollback were performed as part of this evidence, so zero downtime and automatic rollback are not claimed. The earlier rollback-warning screenshot remains above as the before-state.

### Procedure used and checks for future rehearsals
Run AWS commands yourself using the existing temporary profile. Do not recreate the database, rerun schema initialization or change the verified image just to get another task-definition revision.

First verify the present service configuration:

```bash
aws ecs describe-services \
  --cluster canopyops-demo \
  --services canopyops-ecsv1-api-service-5rv6pkpe \
  --region eu-west-2 \
  --profile canopy-terraform \
  --query 'services[0].{Desired:desiredCount,Running:runningCount,Pending:pendingCount,Controller:deploymentController.type,Configuration:deploymentConfiguration,Definition:taskDefinition,Deployments:deployments[].{ID:id,State:rolloutState,Reason:rolloutStateReason}}' \
  --output json --no-cli-pager

aws elbv2 describe-target-health \
  --target-group-arn arn:aws:elasticloadbalancing:eu-west-2:667819981432:targetgroup/canopyops-ecsv1-api/8183c6d4740980cc \
  --region eu-west-2 \
  --profile canopy-terraform \
  --query 'TargetHealthDescriptions[].{IP:Target.Id,State:TargetHealth.State,Reason:TargetHealth.Reason}' \
  --output table --no-cli-pager

curl --fail --connect-timeout 5 --max-time 15 \
  https://canopyops.faraazmo.co.uk/health/ready
```

Confirm desired=1, running=1, pending=0; controller `ECS`; the expected API task definition; a healthy target; verified HTTPS readiness; and no overlapping deployment. Check whether a `COMPLETED` rollback candidate is available. If the configuration differs or the endpoint fails, investigate before replacing the working task.

Then start one rolling deployment of the same saved task definition. Minimum healthy 100% keeps the existing healthy task while maximum 200% permits a replacement task; temporary overlap incurs extra Fargate/IP usage. Circuit-breaker rollback remains enabled.

```bash
aws ecs update-service \
  --cluster canopyops-demo \
  --service canopyops-ecsv1-api-service-5rv6pkpe \
  --deployment-configuration 'minimumHealthyPercent=100,maximumPercent=200,deploymentCircuitBreaker={enable=true,rollback=true}' \
  --force-new-deployment \
  --region eu-west-2 \
  --profile canopy-terraform \
  --query 'service.deployments[].{ID:id,Status:status,State:rolloutState,Definition:taskDefinition}' \
  --output json --no-cli-pager
```

Record the new PRIMARY deployment ID. Do not submit repeated force-deploy requests. Recheck that specific deployment until it reaches `COMPLETED`; a different older deployment becoming healthy after rollback does not count as this rollout succeeding. Confirm the replacement task is healthy, the desired/running/pending counts settle at 1/1/0, the ALB target is healthy and HTTPS readiness still passes. Preserve any failure reason instead of hiding it.

A successful replacement with these settings demonstrates a rolling-deployment rehearsal. Proving zero downtime additionally requires recording request results throughout the rollout. A deliberate failed-release rollback test is separate and remains outstanding. [AWS update-service documentation](https://docs.aws.amazon.com/cli/latest/reference/ecs/update-service.html)

The successful console capture above has now been added. For future rehearsals, also retain the final deployment metadata, replacement task identity and post-deployment readiness result. Keep the original warning screenshot as the before-state. The $10 additional-usage allowance and 8 December 20:00 London teardown deadline are unchanged; this rehearsal does not authorize leaving resources running indefinitely.
