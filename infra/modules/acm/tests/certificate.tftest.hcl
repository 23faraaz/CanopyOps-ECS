mock_provider "aws" {
  override_during = plan

  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:eu-west-2:123456789012:certificate/00000000-0000-0000-0000-000000000000"
      domain_validation_options = [{
        domain_name           = "tm.example.test"
        resource_record_name  = "_fictional.tm.example.test."
        resource_record_type  = "CNAME"
        resource_record_value = "_fictional.acm-validations.aws."
      }]
    }
  }

  mock_resource "aws_route53_record" {
    defaults = { fqdn = "_fictional.tm.example.test." }
  }
}

variables {
  domain_name = "tm.example.test"
  hosted_zone = {
    id           = "Z0123456789ABCDEF"
    name         = "example.test."
    private_zone = false
  }
}

run "dns_validation_and_validated_output" {
  command = plan

  assert {
    condition     = aws_acm_certificate.this.domain_name == var.domain_name && aws_acm_certificate.this.validation_method == "DNS" && aws_acm_certificate.this.key_algorithm == "RSA_2048"
    error_message = "Request the intended DNS-validated public certificate."
  }

  assert {
    condition     = length(aws_route53_record.validation) == 1 && aws_route53_record.validation["tm.example.test"].zone_id == var.hosted_zone.id && aws_route53_record.validation["tm.example.test"].name == "_fictional.tm.example.test." && aws_route53_record.validation["tm.example.test"].type == "CNAME" && aws_route53_record.validation["tm.example.test"].records == toset(["_fictional.acm-validations.aws."])
    error_message = "Validation must use the requested zone and ACM's matching CNAME token."
  }

  assert {
    condition     = toset(aws_acm_certificate_validation.this.validation_record_fqdns) == toset(["_fictional.tm.example.test."]) && output.certificate_arn == aws_acm_certificate_validation.this.certificate_arn && output.certificate_arn == "arn:aws:acm:eu-west-2:123456789012:certificate/00000000-0000-0000-0000-000000000000"
    error_message = "The listener-facing ARN must depend on the validation waiter."
  }
}

run "existing_dns_is_not_overwritten" {
  command = plan

  assert {
    condition     = !aws_route53_record.validation["tm.example.test"].allow_overwrite && aws_route53_record.validation["tm.example.test"].ttl == 300 && one(aws_acm_certificate.this.options).certificate_transparency_logging_preference == "ENABLED"
    error_message = "Do not silently overwrite existing DNS; keep bounded TTL and certificate transparency enabled."
  }
}

run "private_zone_rejected" {
  command = plan

  variables {
    hosted_zone = { id = "Z0123456789ABCDEF", name = "example.test.", private_zone = true }
  }
  expect_failures = [aws_acm_certificate.this]
}

run "unrelated_zone_rejected" {
  command = plan

  variables {
    hosted_zone = { id = "Z0123456789ABCDEF", name = "other.test.", private_zone = false }
  }
  expect_failures = [aws_acm_certificate.this]
}

run "wildcard_hostname_rejected" {
  command = plan
  variables {
    domain_name = "*.example.test"
  }
  expect_failures = [var.domain_name]
}

run "invalid_zone_id_rejected" {
  command = plan
  variables {
    hosted_zone = { id = "not-a-zone-id", name = "example.test.", private_zone = false }
  }
  expect_failures = [var.hosted_zone]
}
