# Troubleshooting ALB health checks, DNS and HTTPS

On 8 December 2026, the ClickOps deployment reached one running Fargate API task and a healthy ALB target. The project owner subsequently confirmed the website worked after completing HTTPS setup. This record separates the failures we observed rather than treating every timeout as the same problem.

## Symptoms and fixes

| Symptom | Evidence we inspected | Correction |
| --- | --- | --- |
| ALB target reported `Target.Timeout` while the application logged local `/health/ready` requests returning 200 | Uvicorn listened on `0.0.0.0:8000`; target group used HTTP, traffic port 8000, `/health/ready` and success code 200. The ALB group's outbound TCP 8000 rule pointed back to the ALB group itself. | Changed the outbound destination to the application security group. Local readiness alone had not proved ALB-to-task connectivity. |
| Target timeouts continued | `describe-load-balancers` showed the ALB was attached to the VPC's default group, while the application's inbound rule trusted the intended ALB group. | Replaced the ALB's attached default group with the intended ALB security group. Verified both the rule contents and actual attachments. |
| Repeated task replacement and draining targets | Service events showed failed deployment/draining activity. Task network-interface metadata confirmed the application group was attached; the subnet ACL allowed traffic in both directions. | Left the ACL unchanged. After correcting the security groups, checked fresh service and target-health output rather than old stopped tasks or events. No public TCP 8000 rule was added. |
| `curl: (6) Could not resolve host` for the custom domain | Route 53's public zone existed, but its A alias still referenced the earlier `canopyops-demo-alb-1152953441...` load balancer. DNS output included the Route 53 SOA. | Updated the existing A alias to `canopyops-ecsv1-alb`. Preserved delegation, SOA and certificate-validation records; did not create a duplicate zone. |
| HTTPS connection timeout, discussed as curl error 28 | CLI output showed only an HTTP:80 listener. The attached ALB group had inbound TCP 80 but no inbound TCP 443. | Added inbound TCP 443 to the ALB group and created an HTTPS:443 listener forwarding to the existing API target group. Selected the issued ACM certificate for `canopyops.faraazmo.co.uk` in eu-west-2 and the console-recommended TLS 1.2/1.3 security policy. |

Curl code 6 means hostname resolution failed. Code 28 means an operation exceeded its configured timeout; that code alone does not identify a security-group or listener problem. We used AWS metadata to identify the missing configuration. [curl error reference](https://curl.se/libcurl/c/libcurl-errors.html)

## Final traffic path

```mermaid
flowchart LR
  Browser[Browser / HTTPS 443] --> DNS[Route 53 A alias]
  DNS --> ALB[Public ALB / ACM certificate]
  ALB -->|HTTP 8000 / SG reference| API[Fargate API / canopy_reader]
  API -->|Verified TLS / TCP 5432| RDS[(Private Single-AZ PostgreSQL)]
```

The public ALB spans public subnets in eu-west-2a and eu-west-2b. Fargate uses public subnets with an explicitly assigned public IP for outbound connectivity, but its application port accepts inbound connections only from the ALB security group. The database remains private. This small rehearsal uses one API task and Single-AZ RDS; it is not proof of high availability.

| Connection | Allowed path |
| --- | --- |
| Browser to ALB | Public TCP 80 and 443 to the ALB group |
| ALB to API | ALB outbound TCP 8000 to app group; app inbound TCP 8000 from ALB group |
| API to PostgreSQL | App outbound TCP 5432 to database group; database inbound TCP 5432 from app group |
| Task outbound AWS access | App outbound TCP 443; AWS permissions separately scoped by execution role |

The API has only its reader secret. The finite generator used writer credentials; the bootstrap task used administrator credentials separately. We did not fix connectivity by assigning the administrator secret to the API, granting broad IAM permissions, disabling database certificate checks or exposing PostgreSQL publicly.

## Diagnostic sequence used

1. Read the exact failure: target timeout, name-resolution error, client timeout or ECS startup error.
2. Checked local readiness and server bind address, then independently inspected ALB target health.
3. Compared security-group rules with the groups actually attached to the ALB and task ENI. A correctly configured but unattached group could not authorize the expected path.
4. Checked subnet ACLs without changing their working rules.
5. Rechecked current desired/running/pending counts and deployment state after the corrections.
6. Inspected the custom-domain alias, then the HTTPS listener and ALB inbound port 443.
7. Retested the HTTPS URL with certificate verification enabled. We did not use `curl -k` as an acceptance test.

Useful read-only AWS CLI operations were `elbv2 describe-target-health`, `describe-target-groups`, `describe-load-balancers` and `describe-listeners`; `ec2 describe-security-group-rules`, `describe-network-interfaces` and `describe-network-acls`; `ecs describe-services`; and `route53 list-resource-record-sets`.

For the client check:

```bash
curl --fail --connect-timeout 5 --max-time 15 \
  https://canopyops.faraazmo.co.uk/health/ready
```

The expected successful readiness response is `{"status":"ready"}`. Request a fresh result when verifying a later deployment; do not treat an old screenshot as current health.

## Recorded outcome and remaining evidence

The supplied CLI output showed desired=1, running=1, pending=0, deployment state `COMPLETED`, and a healthy target with no failure reason. The owner then confirmed the website worked after the HTTPS changes. The [browser, target-health and service screenshots are now recorded](ecs-deployment-rca.md). The service capture includes a rollback-failed warning and is retained as troubleshooting evidence. A later successful redeployment screenshot is now included in that record, alongside the original warning. Final post-redeployment HTTPS curl output has not yet been supplied.

Capture the browser with the HTTPS hostname and dashboard visible, the final readiness response, HTTPS listener/certificate, and healthy service/target. Also capture the local Prometheus/Grafana metrics separately, including the time range; they are not evidence of cloud-hosted monitoring.

HTTP-to-HTTPS redirection has not yet been verified. Terraform modules, the new delivery pipelines, recovery tests and teardown are separate work and are not marked complete by this troubleshooting result. The demo URL can stop working after the temporary AWS resources are removed.

Further guidance: [AWS ALB troubleshooting](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-troubleshooting.html), [ALB security groups](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-update-security-groups.html), [HTTPS listeners](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/create-https-listener.html).
