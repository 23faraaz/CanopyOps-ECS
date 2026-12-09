output "identifier" {
  description = "Database instance identifier for metadata checks."
  value       = aws_db_instance.this.identifier
}

output "address" {
  description = "Private RDS DNS hostname for application connections using verify-full TLS."
  value       = aws_db_instance.this.address
}

output "port" {
  description = "PostgreSQL TCP port."
  value       = aws_db_instance.this.port
}

output "database_name" {
  description = "Initial application database created by RDS; schema initialization remains separate."
  value       = aws_db_instance.this.db_name
}

output "master_secret_arn" {
  description = "RDS-managed administrator secret ARN for the one-off bootstrap execution role only."
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}

output "runtime_secret_arns" {
  description = "Reader/writer secret-container ARNs; no password values are managed by Terraform."
  value       = { for name, secret in aws_secretsmanager_secret.runtime : name => secret.arn }
}
