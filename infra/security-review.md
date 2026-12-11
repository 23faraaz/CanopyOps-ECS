# Pending security decisions for the ECSv1 rehearsal

Status: pending owner review. No active scanner waiver or ignore rule has been added. No AWS deployment is authorized by this file.

On 10 December 2026, TFLint 0.66.0 Terraform-language checks passed recursively against the complete public application fixture. This did not install/run the separate AWS ruleset. Trivy 0.76.2 config scanning ran offline with embedded checks and HIGH/CRITICAL exit-code enforcement. It reported two findings and exited 1. No private variable files, AWS state/plans, secret values or credentials were supplied. Embedded checks are not proof of current complete compliance or image vulnerability status.

| Finding | Exact Terraform resource | Existing design | Proposed decision |
| --- | --- | --- | --- |
| AWS-0053 / HIGH | module.alb.aws_lb.this (`modules/alb/main.tf`) | Internet-facing ALB required by the ECSv1 custom-domain demo | Approve only this public entry point through 17 December 2026, subject to confirmed 80/443-only ALB ingress, 80-to-443 redirect and validated regional TLS certificate |
| AWS-0104 / CRITICAL | module.security.aws_vpc_security_group_egress_rule.application_https (`modules/security/main.tf`) | Application tasks use explicit public IPs and TCP 443 egress for ECR/S3 image pulls, Secrets Manager and CloudWatch without NAT/private endpoints | Approve only this TCP 443 egress rule through 17 December 2026; acknowledge that it can reach non-AWS HTTPS destinations |

The second rule is unrestricted by destination IP, not by port/protocol. It does not grant inbound access, arbitrary outbound ports or public PostgreSQL. The other outbound rule is PostgreSQL 5432 to the database group only. Security-group-only filtering cannot limit 443 to AWS domain names. Private endpoints or egress filtering would require a separately reviewed architecture/cost change.

Required safeguards remain enforced and tested: ALB-only application ingress on 8000, application-only PostgreSQL ingress on 5432, private encrypted RDS with verified TLS clients, no default-group rules, separate secret scopes, no administrator access for API/writer, digest pinning, zero initial tasks, disabled ECS Exec and non-root/read-only containers.

If approved, add only expiring resource-local annotations for those two resources, keep the scanner's HIGH/CRITICAL failure mode active for everything else, and verify removal/expiry still exposes the findings. Do not add broad/global ignores, suppress all public resources, reduce severity or reinterpret this document as an active waiver. No exception is proposed for any other resource or for container-image CVEs.

A public ALB and port-restricted HTTPS egress are deliberate tradeoffs, not claims of risk removal. The exception expiry is not a compute runtime allowance. A current budget, fresh image scan and supervised teardown deadline must be separately reviewed before provisioning. ALB access logging is now enabled in source with a private dedicated bucket; actual delivery must be verified after apply.


## ALB log encryption scanner finding

AWS-0132 (HIGH) flags the managed log bucket because it uses SSE-S3 rather than a customer-managed KMS key. AWS ALB access-log delivery supports only SSE-S3. Public access is blocked, ACLs disabled, delivery scoped by region/account/path, and logs expire after seven days. This compatibility finding remains unsuppressed; no security exception has been approved by this change. The earlier two findings also remain open. See [AWS requirements](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html).
