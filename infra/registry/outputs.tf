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