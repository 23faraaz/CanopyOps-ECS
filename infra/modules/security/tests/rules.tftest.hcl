mock_provider "aws" {
  override_during = plan

  override_resource {
    target = aws_security_group.this["alb"]
    values = { id = "sg-0aaaaaaaaaaaaaaaa" }
  }
  override_resource {
    target = aws_security_group.this["application"]
    values = { id = "sg-0bbbbbbbbbbbbbbbb" }
  }
  override_resource {
    target = aws_security_group.this["postgres"]
    values = { id = "sg-0cccccccccccccccc" }
  }
}

variables {
  name   = "canopyops-test"
  vpc_id = "vpc-0123456789abcdef0"
}

run "public_ingress_is_alb_only" {
  command = plan

  assert {
    condition     = toset(keys(aws_security_group.this)) == toset(["alb", "application", "postgres"]) && alltrue([for group in aws_security_group.this : group.vpc_id == var.vpc_id])
    error_message = "All three groups must belong to the supplied application VPC."
  }

  assert {
    condition = length(aws_vpc_security_group_ingress_rule.public_listener) == 2 && alltrue([
      for rule in aws_vpc_security_group_ingress_rule.public_listener : rule.security_group_id == "sg-0aaaaaaaaaaaaaaaa" && rule.cidr_ipv4 == "0.0.0.0/0" && rule.ip_protocol == "tcp" && contains([80, 443], rule.from_port) && rule.to_port == rule.from_port
    ])
    error_message = "Only ALB HTTP and HTTPS listeners may have public ingress."
  }

  assert {
    condition = length(aws_vpc_security_group_ingress_rule.connection) == 2 && alltrue([
      for rule in aws_vpc_security_group_ingress_rule.connection : rule.cidr_ipv4 == null && rule.cidr_ipv6 == null && rule.ip_protocol == "tcp" && rule.from_port == rule.to_port
    ])
    error_message = "Application and database ingress must use group references, not public CIDRs."
  }
}

run "service_connections_are_scoped" {
  command = plan

  assert {
    condition     = aws_vpc_security_group_egress_rule.connection["alb_to_application"].security_group_id == "sg-0aaaaaaaaaaaaaaaa" && aws_vpc_security_group_egress_rule.connection["alb_to_application"].referenced_security_group_id == "sg-0bbbbbbbbbbbbbbbb" && aws_vpc_security_group_egress_rule.connection["alb_to_application"].from_port == 8000 && aws_vpc_security_group_ingress_rule.connection["alb_to_application"].security_group_id == "sg-0bbbbbbbbbbbbbbbb" && aws_vpc_security_group_ingress_rule.connection["alb_to_application"].referenced_security_group_id == "sg-0aaaaaaaaaaaaaaaa" && aws_vpc_security_group_ingress_rule.connection["alb_to_application"].from_port == 8000
    error_message = "ALB egress and application ingress must reference opposite groups on port 8000, never the ALB itself."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.connection["application_to_postgres"].security_group_id == "sg-0bbbbbbbbbbbbbbbb" && aws_vpc_security_group_egress_rule.connection["application_to_postgres"].referenced_security_group_id == "sg-0cccccccccccccccc" && aws_vpc_security_group_egress_rule.connection["application_to_postgres"].from_port == 5432 && aws_vpc_security_group_ingress_rule.connection["application_to_postgres"].security_group_id == "sg-0cccccccccccccccc" && aws_vpc_security_group_ingress_rule.connection["application_to_postgres"].referenced_security_group_id == "sg-0bbbbbbbbbbbbbbbb" && aws_vpc_security_group_ingress_rule.connection["application_to_postgres"].from_port == 5432
    error_message = "PostgreSQL must accept only application-group connections on port 5432."
  }

  assert {
    condition = length(aws_vpc_security_group_egress_rule.connection) == 2 && alltrue([
      for rule in aws_vpc_security_group_egress_rule.connection : rule.security_group_id != "sg-0cccccccccccccccc" && rule.cidr_ipv4 == null && rule.cidr_ipv6 == null && rule.ip_protocol == "tcp" && rule.to_port == rule.from_port
    ]) && aws_vpc_security_group_egress_rule.application_https.security_group_id == "sg-0bbbbbbbbbbbbbbbb" && aws_vpc_security_group_egress_rule.application_https.ip_protocol == "tcp" && aws_vpc_security_group_egress_rule.application_https.cidr_ipv4 == "0.0.0.0/0" && aws_vpc_security_group_egress_rule.application_https.from_port == 443 && aws_vpc_security_group_egress_rule.application_https.to_port == 443
    error_message = "Database must have no explicit egress, and public application egress must be HTTPS only."
  }

  assert {
    condition     = output.security_group_ids["alb"] == "sg-0aaaaaaaaaaaaaaaa" && output.security_group_ids["application"] == "sg-0bbbbbbbbbbbbbbbb" && output.security_group_ids["postgres"] == "sg-0cccccccccccccccc"
    error_message = "Outputs must expose the correct named groups to their consuming modules."
  }
}

run "invalid_vpc_id_rejected" {
  command = plan
  variables {
    vpc_id = "not-a-vpc-id"
  }
  expect_failures = [var.vpc_id]
}
