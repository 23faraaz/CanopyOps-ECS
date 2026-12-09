output "vpc_id" {
  description = "ID of the Terraform-managed application VPC."
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "Named public subnet IDs for the future ALB and ECS modules."
  value       = module.vpc.public_subnet_ids
}

output "database_subnet_ids" {
  description = "Named isolated subnet IDs for the future database module."
  value       = module.vpc.database_subnet_ids
}

output "subnet_cidrs" {
  description = "Subnet CIDRs for reviewing the network layout."
  value       = module.vpc.subnet_cidrs
}

output "security_group_ids" {
  description = "Named security groups for the future ALB, ECS and RDS modules."
  value       = module.security.security_group_ids
}

output "database" {
  description = "Private connection metadata and secret identifiers only; schema/users require separate initialization."
  value = {
    identifier          = module.database.identifier
    address             = module.database.address
    port                = module.database.port
    database_name       = module.database.database_name
    master_secret_arn   = module.database.master_secret_arn
    runtime_secret_arns = module.database.runtime_secret_arns
  }
}

output "certificate_arn" {
  description = "New DNS-validated regional certificate ARN for the future ALB HTTPS listener."
  value       = module.acm.certificate_arn
}

output "application_domain_name" {
  description = "Planned application hostname; an ALB listener and A alias are still required."
  value       = module.acm.domain_name
}
