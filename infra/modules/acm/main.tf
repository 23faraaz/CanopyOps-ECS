locals {
  zone_name = trimsuffix(var.hosted_zone.name, ".")
}

resource "aws_acm_certificate" "this" {
  domain_name       = var.domain_name
  validation_method = "DNS"
  key_algorithm     = "RSA_2048"

  options {
    certificate_transparency_logging_preference = "ENABLED"
  }

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = !var.hosted_zone.private_zone
      error_message = "ACM public certificate validation requires a public hosted zone."
    }

    precondition {
      condition     = var.domain_name == local.zone_name || endswith(var.domain_name, ".${local.zone_name}")
      error_message = "The application hostname must belong to the selected hosted zone."
    }
  }

  tags = merge(var.tags, { Name = var.domain_name })
}

resource "aws_route53_record" "validation" {
  # The key is an input, known before ACM returns its validation token.
  for_each = toset([var.domain_name])

  zone_id = var.hosted_zone.id
  name = one([
    for option in aws_acm_certificate.this.domain_validation_options : option.resource_record_name
    if option.domain_name == each.key
  ])
  type = "CNAME"
  records = [one([
    for option in aws_acm_certificate.this.domain_validation_options : option.resource_record_value
    if option.domain_name == each.key
  ])]
  ttl             = 300
  allow_overwrite = false
}

resource "aws_acm_certificate_validation" "this" {
  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = [for record in aws_route53_record.validation : record.fqdn]

  timeouts {
    create = "45m"
  }
}
