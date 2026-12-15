locals {
  groups = {
    alb         = "Public HTTP and HTTPS entry point"
    application = "Application traffic from the ALB only"
    postgres    = "Private PostgreSQL traffic from application tasks only"
  }

  public_listeners = {
    http  = 80
    https = 443
  }

  connections = {
    alb_to_application = {
      source      = "alb"
      destination = "application"
      port        = 8000
      description = "ALB requests and readiness checks to the API"
    }
    application_to_postgres = {
      source      = "application"
      destination = "postgres"
      port        = 5432
      description = "Application PostgreSQL connections"
    }
  }
}

resource "aws_security_group" "this" {
  for_each = local.groups

  name        = "${var.name}-${each.key}"
  description = each.value
  vpc_id      = var.vpc_id

  # Keep all rules in separate resources to avoid circular group dependencies.
  # The provider removes AWS's default allow-all egress when creating each group.
  tags = merge(var.tags, { Name = "${var.name}-${each.key}" })
}

resource "aws_vpc_security_group_ingress_rule" "public_listener" {
  for_each = local.public_listeners

  security_group_id = aws_security_group.this["alb"].id
  description       = "Public ${upper(each.key)} listener"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value

  tags = merge(var.tags, { Name = "${var.name}-public-${each.key}" })
}

resource "aws_vpc_security_group_ingress_rule" "connection" {
  for_each = local.connections

  security_group_id            = aws_security_group.this[each.value.destination].id
  referenced_security_group_id = aws_security_group.this[each.value.source].id
  description                  = each.value.description
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port

  tags = merge(var.tags, { Name = "${var.name}-${each.key}-ingress" })
}

resource "aws_vpc_security_group_egress_rule" "connection" {
  for_each = local.connections

  security_group_id            = aws_security_group.this[each.value.source].id
  referenced_security_group_id = aws_security_group.this[each.value.destination].id
  description                  = each.value.description
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port

  tags = merge(var.tags, { Name = "${var.name}-${each.key}-egress" })
}

# Demo tasks need HTTPS for AWS APIs/image pulls without NAT/endpoints. Destinations are unrestricted.
# Owner-approved through 17 Dec 2026; this exception applies only to TCP 443.
#trivy:ignore:AVD-AWS-0104[from_port=443,to_port=443,ip_protocol=tcp]:exp:2026-12-17
resource "aws_vpc_security_group_egress_rule" "application_https" {
  security_group_id = aws_security_group.this["application"].id
  description       = "HTTPS for image pulls and AWS APIs in the public-subnet no-NAT design"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443

  tags = merge(var.tags, { Name = "${var.name}-application-https" })
}
