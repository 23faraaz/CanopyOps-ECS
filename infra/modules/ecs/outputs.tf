output "cluster_name" {
  description = "Dedicated application cluster name; not the old canopyops-demo cluster."
  value       = aws_ecs_cluster.this.name
}

output "cluster_arn" {
  description = "Application cluster ARN for scoped operations."
  value       = aws_ecs_cluster.this.arn
}

output "service_name" {
  description = "API service name for health/deployment metadata checks."
  value       = aws_ecs_service.api.name
}

output "api_desired_count" {
  description = "Configured API task count; initially zero."
  value       = aws_ecs_service.api.desired_count
}

output "task_definition_arns" {
  description = "Exact task definition revisions; writer/bootstrap are manual one-off tasks, not services."
  value       = { for name, definition in aws_ecs_task_definition.this : name => definition.arn }
}

output "execution_role_arns" {
  description = "Scoped ECS agent execution roles; only bootstrap can inject the administrator secret."
  value       = { for name, role in aws_iam_role.execution : name => role.arn }
}

output "task_role_arn" {
  description = "Application task role with no attached AWS API permissions."
  value       = aws_iam_role.task.arn
}

output "image_uri" {
  description = "Digest-pinned image reference; does not attest to current scan results or image availability."
  value       = local.image_uri
}

output "log_group_name" {
  description = "Explicit log group shared by tasks with separate stream prefixes."
  value       = aws_cloudwatch_log_group.this.name
}

output "run_task_network" {
  description = "Non-secret public subnet/group configuration for approved one-off task runs."
  value = {
    subnets          = values(var.subnet_ids)
    security_groups  = [var.security_group_id]
    assign_public_ip = true
    platform_version = "1.4.0"
  }
}
