output "repository_name" {
  description = "Repository name used by publishing commands."
  value       = aws_ecr_repository.this.name
}

output "repository_arn" {
  description = "Repository ARN for scoped pull/push IAM policies."
  value       = aws_ecr_repository.this.arn
}

output "repository_url" {
  description = "Repository URL; deployment images append an immutable digest."
  value       = aws_ecr_repository.this.repository_url
}

output "lifecycle_policy_preview" {
  description = "Candidate lifecycle policy JSON for preview; outputting it does not enable expiration."
  value       = local.lifecycle_policy_json
}
