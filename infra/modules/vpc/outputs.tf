output "vpc_id" {
  description = "VPC ID for security groups and other application modules."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "Named public subnet IDs for the ALB and Fargate networking."
  value = {
    for name, subnet in var.subnets : name => aws_subnet.this[name].id if subnet.tier == "public"
  }
}

output "database_subnet_ids" {
  description = "Named isolated subnet IDs for the RDS subnet group."
  value = {
    for name, subnet in var.subnets : name => aws_subnet.this[name].id if subnet.tier == "database"
  }
}

output "subnet_cidrs" {
  description = "Derived CIDRs keyed by the stable subnet names."
  value       = local.subnet_cidrs
}

output "public_route_table_id" {
  description = "Public routing table containing the internet-gateway route."
  value       = aws_route_table.public.id
}

output "database_route_table_id" {
  description = "Isolated database routing table; it has no internet or NAT route."
  value       = aws_route_table.database.id
}
