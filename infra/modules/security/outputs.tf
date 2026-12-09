output "security_group_ids" {
  description = "Named group IDs for the ALB, application tasks and private PostgreSQL instance."
  value       = { for name, group in aws_security_group.this : name => group.id }
}
