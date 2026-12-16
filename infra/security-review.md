# Scoped security exceptions for the ECSv1 rehearsal

Owner decision: on 15 December 2026, the project owner selected the documented scoped-exception approach. Both exceptions expire on 17 December 2026. This record does not authorize an AWS apply or GitHub push.

| Finding | Exact resource | Accepted reason | Limits |
| --- | --- | --- | --- |
| AWS-0053 / HIGH | module.alb.aws_lb.this | Public ALB is the required HTTPS demo entry point | This ALB only; 80/443 ingress, HTTP-to-HTTPS redirect, ACM TLS and private application/database ingress remain enforced |
| AWS-0104 / CRITICAL | module.security.aws_vpc_security_group_egress_rule.application_https | Public-IP tasks need AWS APIs/image pulls in the no-NAT/no-endpoint design | This rule only, TCP 443 only; destinations remain unrestricted and may include non-AWS hosts |

Inline Trivy annotations sit immediately above the two resources. The egress annotation additionally matches from_port=443, to_port=443 and ip_protocol=tcp, so widening ports/protocol must not remain covered. No global ignore file, severity reduction, continue-on-error or scanner disable is used. Other HIGH/CRITICAL findings remain blocking. Expired exceptions require a fresh review; do not silently extend them.

Required safeguards remain: ALB-only application ingress on 8000, application-only PostgreSQL ingress on 5432, private encrypted RDS, verified TLS database clients, restricted default security group, separate reader/writer secret scopes, digest-pinned images, non-root/read-only containers, disabled ECS Exec and separate temporary bootstrap access.

These decisions accept specific design risks; they do not remove them. HTTPS egress is a port restriction, not an AWS-domain restriction. The exception expiry is not a compute-runtime allowance or budget cap. Review current spending and a supervised teardown deadline separately.

## Separate ALB log encryption finding

AWS-0132 (HIGH) flags SSE-S3 rather than a customer-managed KMS key. AWS ALB access-log delivery supports only SSE-S3. The log bucket remains encrypted/private with scoped delivery and seven-day lifecycle expiry. This third finding is NOT covered by the above exceptions and remains unsuppressed if the scanner reports it.

References: [Trivy inline exceptions and expiry](https://trivy.dev/docs/latest/scanner/misconfiguration/config/config/#filtering-resources-by-inline-comments), [AWS ALB logging requirements](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html).
## Offline verification (15 December 2026)

Trivy 0.76.2 with embedded rules suppressed exactly the approved ALB/egress findings. The independent AWS-0132 encryption finding still failed the HIGH/CRITICAL gate. In disposable source-only fixtures, backdating both exceptions restored AWS-0053 and AWS-0104; adding another public ALB and widening the egress port range also restored blocking findings. Fixtures were restored afterward. No AWS credentials, private inputs, live plans/state or actual secret values were used. CI's downloaded rule bundle may report additional findings and must be reviewed independently.

## State-key improvement (15 December 2026)

The owner selected customer-managed KMS for Terraform state. Bootstrap source now configures a retained rotating key and scoped S3-mediated usage. This resolves the state bucket's AWS-0132 configuration finding without an exception. Live adoption requires the staged migration and access verification; no live bucket/key changes were performed by the assistant. The separate ALB log bucket must remain SSE-S3 and its AWS-0132 finding remains unsuppressed.
