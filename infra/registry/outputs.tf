output "repository_name" {
  description = "Retained ECR repository name."
  value       = module.ecr.repository_name
}

output "repository_arn" {
  description = "Repository ARN for future ECS and publishing permissions."
  value       = module.ecr.repository_arn
}

output "repository_url" {
  description = "URL for publishing and digest-pinned ECS images."
  value       = module.ecr.repository_url
}

output "lifecycle_policy_preview" {
  description = "Candidate policy to review with ECR preview before enabling expiration."
  value       = module.ecr.lifecycle_policy_preview
}

output "retention_enabled" {
  description = "Whether Terraform is configured to manage the expiration policy."
  value       = var.enable_lifecycle_policy
}

output "ecr_publish_role_arn" {
  description = "Set this public identifier as the GitHub Actions variable ECR_PUBLISH_ROLE_ARN."
  value       = aws_iam_role.ecr_publish.arn
}

# IAM role ARNs used by GitHub Actions for OIDC authentication.
output "terraform_plan_role_arn" {
  value = aws_iam_role.terraform_ci["plan"].arn
}

output "terraform_deploy_role_arn" {
  value = aws_iam_role.terraform_ci["deploy"].arn
}

output "terraform_destroy_role_arn" {
  value = aws_iam_role.terraform_ci["destroy"].arn
}
# Retained IAM permissions boundaries for ECS application roles.
output "task_boundary_arn" {
  description = "Permissions boundary for the ECS application task role."
  value       = aws_iam_policy.task_boundary.arn
}

output "execution_boundary_arns" {
  description = "Permissions boundaries for ECS execution roles."

  value = {
    for name, policy in aws_iam_policy.execution_boundary :
    name => policy.arn
  }
}
