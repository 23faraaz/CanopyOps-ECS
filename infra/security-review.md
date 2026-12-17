# Scoped security exceptions for the ECSv1 rehearsal

## Current status: 17 December 2026

The two network exceptions below were time-limited through 17 December. Terraform checks #21 passed on 16 December; [checks #22](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50069963756) failed on 17 December and the supplied report again lists AWS-0053 (HIGH) and AWS-0104 (CRITICAL). The earlier passing scan is historical evidence, not a current clean result. These exceptions have not been renewed, the HIGH/CRITICAL gate remains enabled, and no infrastructure redesign was performed merely to remove the findings before teardown.

The separately approved application teardown [completed successfully](https://github.com/23faraaz/CanopyOps-ECS/actions/runs/50079828546). Review the public-ALB and unrestricted-destination TCP 443 choices again before a future deployment. Explicit KMS-only write enforcement remains deferred.

Owner decision: on 15 December 2026, the project owner selected the documented scoped-exception approach. Both exceptions expire on 17 December 2026. This record does not authorize an AWS apply or GitHub push.

| Finding | Exact resource | Accepted reason | Limits |
| --- | --- | --- | --- |
| AWS-0053 / HIGH | module.alb.aws_lb.this | Public ALB is the required HTTPS demo entry point | This ALB only; 80/443 ingress, HTTP-to-HTTPS redirect, ACM TLS and private application/database ingress remain enforced |
| AWS-0104 / CRITICAL | module.security.aws_vpc_security_group_egress_rule.application_https | Public-IP tasks need AWS APIs/image pulls in the no-NAT/no-endpoint design | This rule only, TCP 443 only; destinations remain unrestricted and may include non-AWS hosts |

Inline Trivy annotations sit immediately above the two resources. The currently checked-in egress annotation uses only the rule ID and expiry; the actual rule is TCP 443. It is not currently attribute-constrained, so the annotation must not be described as automatically rejecting every widened port/protocol if renewed. Any future exception must explicitly review that scope. No global suppression of these two network rules, severity reduction, continue-on-error or scanner disable is used. Other HIGH/CRITICAL findings remain blocking. Expired exceptions require a fresh review; do not silently extend them.

Required safeguards remain: ALB-only application ingress on 8000, application-only PostgreSQL ingress on 5432, private encrypted RDS, verified TLS database clients, restricted default security group, separate reader/writer secret scopes, digest-pinned images, non-root/read-only containers, disabled ECS Exec and separate temporary bootstrap access.

These decisions accept specific design risks; they do not remove them. HTTPS egress is a port restriction, not an AWS-domain restriction. The exception expiry is not a compute-runtime allowance or budget cap. Review current spending and a supervised teardown deadline separately.

## Separate ALB log encryption finding

AWS-0132 (HIGH) flags SSE-S3 rather than a customer-managed KMS key. The ALB log bucket used SSE-S3 with private access, scoped delivery and lifecycle expiry. The checked-in `.trivyignore.yaml` separately excludes AWS-0132 for `modules/alb/logging.tf`, with the ALB log-delivery compatibility reason. That path-specific exception is distinct from the two expiring network exceptions. It does not establish that every other bucket is correctly encrypted. The application log bucket and versions were subsequently removed with consent during teardown.

References: [Trivy inline exceptions and expiry](https://trivy.dev/docs/latest/scanner/misconfiguration/config/config/#filtering-resources-by-inline-comments), [AWS ALB logging requirements](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html).
## Offline verification (15 December 2026)

Trivy 0.76.2 with embedded rules suppressed exactly the approved ALB/egress findings. The independent AWS-0132 encryption finding still failed the HIGH/CRITICAL gate. In disposable source-only fixtures, backdating both exceptions restored AWS-0053 and AWS-0104; adding another public ALB and widening the egress port range also restored blocking findings. Fixtures were restored afterward. No AWS credentials, private inputs, live plans/state or actual secret values were used. CI's downloaded rule bundle may report additional findings and must be reviewed independently.

## State-key improvement (15 December 2026)

The owner selected customer-managed KMS for Terraform state and completed the migration. Post-teardown captures show the approved key enabled, rotation enabled, bucket default encryption using aws:kms, versioning enabled and all four public-access blocks enabled. No live bucket/key changes were performed by the assistant. This is distinct from explicit KMS-only write enforcement, which remains deferred, and from re-encryption of historical versions. The ALB compatibility exception is recorded separately above.
