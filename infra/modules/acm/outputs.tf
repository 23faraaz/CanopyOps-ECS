output "certificate_arn" {
  description = "Certificate ARN exposed only after the DNS-validation waiter completes."
  value       = aws_acm_certificate_validation.this.certificate_arn
}

output "domain_name" {
  description = "Hostname covered by this application certificate."
  value       = aws_acm_certificate.this.domain_name
}

output "validation_record_fqdns" {
  description = "Public CNAME names managed for validation and renewal."
  value       = [for record in aws_route53_record.validation : record.fqdn]
}
