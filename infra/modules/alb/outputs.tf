output "load_balancer_arn" {
  description = "ALB ARN for scoped permissions and metadata verification."
  value       = aws_lb.this.arn
}

output "dns_name" {
  description = "AWS ALB DNS name; use the custom hostname for certificate-verified HTTPS."
  value       = aws_lb.this.dns_name
}

output "https_listener_arn" {
  description = "HTTPS listener ARN after the validated certificate is attached."
  value       = aws_lb_listener.https.arn
}

output "target_group_arn" {
  description = "IP target group for the ECS service, exposed after its HTTPS listener association exists."
  value       = aws_lb_target_group.this.arn
  depends_on  = [aws_lb_listener.https]
}

output "application_url" {
  description = "Configured HTTPS URL; this output alone does not prove healthy targets or a working deployment."
  value       = "https://${var.domain_name}"
}

output "access_logging_enabled" {
  description = "Whether ALB access-log delivery is enabled in configuration."
  value       = true
}

output "access_log_bucket_name" {
  description = "Access log destination; logs use the module name prefix and AWSLogs/account path."
  value       = local.access_log_bucket_name
}