# Application load balancer

`variables.tf` accepts the VPC ID, public subnet map, ALB group, validated certificate, hostname and observed zone metadata. `main.tf` creates the ALB, IP target group, HTTPS listener, HTTP redirect and application A alias. `outputs.tf` exposes the target-group/listener ARNs, DNS name, URL and logging status. `versions.tf` declares provider requirements; the root supplies the regional provider.

## Traffic flow

Internet HTTPS -> ALB:443 -> application security group / API:8000. HTTP:80 redirects with HTTP 301 to the canonical custom hostname over HTTPS while preserving path and query. It never forwards application traffic directly. TLS terminates at the ALB; backend HTTP on port 8000 is not end-to-end HTTPS. PostgreSQL connections separately use verified TLS.

The ALB uses exactly the supplied ALB group and two or more public subnets. Root wiring supplies both London AZs from the VPC module. Offline tests verify the input contract and configuration, not real subnet routing, public-IP allocation, listener reachability or healthy targets.

The target group is `ip`, required for Fargate's awsvpc networking, with `/health/ready`, HTTP 200, traffic-port 8000, a five-second timeout and two healthy checks. It uses a generated `api-` name prefix plus consistent tags so replacements can coexist rather than collide with a fixed name. ECS will register/deregister task IPs; there are no manual target attachments. The target-group output waits for the HTTPS listener association to avoid ECS creation racing an unattached group.

HTTPS uses the validated ACM module output and `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`, allowing TLS 1.2/1.3. The module rejects a certificate ARN from another region. It does not allow callers to select a legacy TLS policy. Invalid HTTP headers are dropped, desync mitigation is strictest and deletion protection defaults on.

## DNS ownership

The root shares its hosted-zone metadata between ACM and ALB. This module writes only the new application's A alias, with overwrite disabled. The alias's destination zone ID comes from the ALB, not the hosted zone that contains the record. A DNS collision requires reviewed ownership/import; do not enable blind overwrite. NS/SOA, old application aliases and certificate-validation records are not managed here.

The configured URL will not work until resources are applied and an ECS task is healthy. With services at zero, an empty target group cannot serve the application. A populated plan output does not prove a live website.

## Access logs and cost scope

Access logging is enabled by default. A null `access_log_bucket` creates a private, SSE-S3 encrypted bucket with public access blocked, versioning, scoped delivery and seven-day lifecycle expiry. See [access logging](access-logging.md) for policy details, external-bucket responsibility, delivery acceptance and teardown handling.

The ALB and public IPv4 allocations incur charges even with zero ECS tasks. Review the rehearsal window and current costs before apply. For approved teardown, first disable `alb_deletion_protection` in a reviewed apply, alongside database deletion protection where appropriate; then review the destroy plan. Do not delete bootstrap or registry resources to tear down this application.

## Root connection

```hcl
module "alb" {
  source = "./modules/alb"

  name              = var.name_prefix
  vpc_id            = module.vpc.vpc_id
  subnet_ids        = module.vpc.public_subnet_ids
  security_group_id = module.security.security_group_ids["alb"]
  aws_region        = var.aws_region
  certificate_arn   = module.acm.certificate_arn
  domain_name       = var.domain_name
  hosted_zone       = local.application_hosted_zone
  tags              = var.tags
}
```

The module adds five Terraform entries. If the earlier 34 application entries remain unapplied, expect 39 additions and no updates/deletions. The retained ECR repository remains in its independent registry state. There is no WAF here: this is the original ECSv1 brief, not the separate SQS/Redis/WAF v2 exercise.

References: [AWS ALB TLS policies](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/describe-ssl-policies.html), [ALB access-log prerequisites](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html).

## Offline verification

Terraform 1.17.2 / AWS provider 6.75.0 validation passed for this module and the application-root wiring. All nine mock cases passed: public ALB/IP readiness, HTTPS forwarding/HTTP redirect, new-ALB alias, external bucket override and managed-bucket security, invalid subnet count, cross-region certificate, private zone and unrelated zone. Tests ran with networking disabled and fictional inputs. No AWS credentials, private variable files, saved plans, state or log contents were read. Live TLS, target reachability, log delivery, regional policy availability and costs still need deployment acceptance checks.
