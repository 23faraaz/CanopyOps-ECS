output "vpc_id" {
  description = "ID of the Terraform-managed application VPC."
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "Named public subnet IDs for the ALB and ECS modules."
  value       = module.vpc.public_subnet_ids
}

output "database_subnet_ids" {
  description = "Named isolated subnet IDs used by the database module."
  value       = module.vpc.database_subnet_ids
}

output "subnet_cidrs" {
  description = "Subnet CIDRs for reviewing the network layout."
  value       = module.vpc.subnet_cidrs
}

output "security_group_ids" {
  description = "Named security groups for the ALB, ECS and RDS modules."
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
  description = "New DNS-validated regional certificate ARN for the ALB HTTPS listener."
  value       = module.acm.certificate_arn
}

output "application_domain_name" {
  description = "Configured application hostname; a live HTTPS check is still required after deployment."
  value       = module.acm.domain_name
}

output "application_url" {
  description = "Configured HTTPS URL; the application needs healthy ECS targets before it can serve requests."
  value       = module.alb.application_url
}

output "load_balancer" {
  description = "ALB metadata for ECS wiring and verification; no secret values."
  value = {
    arn                    = module.alb.load_balancer_arn
    dns_name               = module.alb.dns_name
    target_group_arn       = module.alb.target_group_arn
    https_listener_arn     = module.alb.https_listener_arn
    access_logging_enabled = module.alb.access_logging_enabled
  }
}

output "ecs" {
  description = "Non-secret task/service metadata for approved initialization and deployment checks."
  value = {
    cluster_name         = module.ecs.cluster_name
    cluster_arn          = module.ecs.cluster_arn
    service_name         = module.ecs.service_name
    api_desired_count    = module.ecs.api_desired_count
    task_definition_arns = module.ecs.task_definition_arns
    execution_role_arns  = module.ecs.execution_role_arns
    task_role_arn        = module.ecs.task_role_arn
    image_uri            = module.ecs.image_uri
    log_group_name       = module.ecs.log_group_name
    run_task_network     = module.ecs.run_task_network
  }
}
