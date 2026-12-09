# Application security groups

Creates three groups in the VPC supplied by the caller. `variables.tf` accepts the VPC ID, shared name and tags. `main.tf` uses `for_each` for named groups, listener rules and service connections. `outputs.tf` exposes a map of group IDs. `versions.tf` declares provider requirements; the caller configures the provider.

| Group | Direction | TCP port | Source/destination |
| --- | --- | --- | --- |
| ALB | Inbound | 80 | Public IPv4 |
| ALB | Inbound | 443 | Public IPv4 |
| ALB | Outbound | 8000 | Application group |
| Application | Inbound | 8000 | ALB group |
| Application | Outbound | 5432 | PostgreSQL group |
| Application | Outbound | 443 | Public IPv4 |
| PostgreSQL | Inbound | 5432 | Application group |

PostgreSQL has no explicit outbound rules. Security groups are stateful, so replies to allowed inbound traffic do not require a matching outbound rule. This does not allow the database to initiate arbitrary outbound connections.

Only ALB listeners accept public inbound traffic. Application/database ingress uses security-group references, not CIDRs or hardcoded IDs. The shared connection map generates both directions of each allowed connection. The ALB egress destination is the application group, not the ALB itself.

Public application HTTPS egress supports ECR/S3 image downloads, Secrets Manager and CloudWatch in the no-NAT design. `0.0.0.0/0` on TCP 443 can also reach non-AWS HTTPS destinations; a security group is not a domain allowlist. Tasks will require explicit public-IP assignment and public routing. Private endpoints would be a separate architecture and cost decision.

No SSH, metrics ingress, IPv6 ingress, public database rule or wildcard protocol rule is created. There is no input allowing callers to add arbitrary rule maps or public database access. Do not attach extra permissive groups to application or database interfaces: rules from multiple groups are additive.

## Root connection

```hcl
module "security" {
  source = "./modules/security"

  name   = var.name_prefix
  vpc_id = module.vpc.vpc_id
  tags   = var.tags
}
```

The future ALB, ECS and RDS modules will consume `module.security.security_group_ids["alb"]`, `["application"]` and `["postgres"]` respectively. No explicit `depends_on` is needed: the VPC reference creates the dependency.

The module adds ten Terraform resource entries: three groups, four inbound rules and three outbound rules. The VPC-only milestone had fourteen entries; if nothing has been applied or otherwise changed, the combined plan should show twenty-four additions and no changes/deletions. Review the actual plan rather than assuming that count.

Mock tests verify group placement, public port boundaries, exact cross-group connections, no database egress and invalid VPC ID rejection. These are offline configuration checks, not live reachability, vulnerability scanning or deployment proof. Live network acceptance comes after deployment.

References: [AWS security-group behaviour](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html), [provider guidance on separate rule resources](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group).
