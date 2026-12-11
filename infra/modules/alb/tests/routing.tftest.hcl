mock_provider "aws" {
  override_during = plan

  mock_resource "aws_lb" {
    defaults = {
      arn      = "arn:aws:elasticloadbalancing:eu-west-2:123456789012:loadbalancer/app/fictional/0123456789abcdef"
      dns_name = "fictional.eu-west-2.elb.amazonaws.com"
      zone_id  = "Z35SXDOTRQ7X7K"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:eu-west-2:123456789012:targetgroup/fictional/0123456789abcdef"
    }
  }
}

variables {
  aws_account_id    = "123456789012"
  name              = "canopyops-test"
  vpc_id            = "vpc-0123456789abcdef0"
  subnet_ids        = { public-a = "subnet-0123456789abcdef0", public-b = "subnet-0123456789abcdef1" }
  security_group_id = "sg-0123456789abcdef0"
  aws_region        = "eu-west-2"
  certificate_arn   = "arn:aws:acm:eu-west-2:123456789012:certificate/00000000-0000-0000-0000-000000000000"
  domain_name       = "tm.example.test"
  hosted_zone       = { id = "Z0123456789ABCDEF", name = "example.test.", private_zone = false }
}

run "public_alb_and_fargate_readiness" {
  command = plan

  assert {
    condition     = !aws_lb.this.internal && aws_lb.this.load_balancer_type == "application" && aws_lb.this.ip_address_type == "ipv4" && aws_lb.this.subnets == toset(values(var.subnet_ids)) && aws_lb.this.security_groups == toset([var.security_group_id]) && aws_lb.this.enable_deletion_protection && aws_lb.this.drop_invalid_header_fields && aws_lb.this.desync_mitigation_mode == "strictest"
    error_message = "The public ALB must use only the intended group/subnets and retain its protection/header settings."
  }

  assert {
    condition     = aws_lb_target_group.this.target_type == "ip" && aws_lb_target_group.this.vpc_id == var.vpc_id && aws_lb_target_group.this.port == 8000 && aws_lb_target_group.this.protocol == "HTTP" && one(aws_lb_target_group.this.health_check).path == "/health/ready" && one(aws_lb_target_group.this.health_check).matcher == "200" && one(aws_lb_target_group.this.health_check).port == "traffic-port"
    error_message = "Fargate needs IP targets and database readiness checks on API port 8000."
  }

  assert {
    condition     = one(aws_lb.this.access_logs).enabled && output.access_logging_enabled && one(aws_lb.this.access_logs).bucket == "canopyops-test-alb-logs-123456789012"
    error_message = "Access logs must be enabled by default in the dedicated bucket."
  }
}

run "https_forward_and_http_redirect" {
  command = plan

  assert {
    condition     = aws_lb_listener.https.protocol == "HTTPS" && aws_lb_listener.https.port == 443 && aws_lb_listener.https.certificate_arn == var.certificate_arn && aws_lb_listener.https.ssl_policy == "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09" && one(aws_lb_listener.https.default_action).type == "forward" && one(aws_lb_listener.https.default_action).target_group_arn == aws_lb_target_group.this.arn
    error_message = "HTTPS must use the validated regional certificate, approved TLS policy and API target group."
  }

  assert {
    condition     = aws_lb_listener.http.protocol == "HTTP" && aws_lb_listener.http.port == 80 && one(aws_lb_listener.http.default_action).type == "redirect" && one(one(aws_lb_listener.http.default_action).redirect).protocol == "HTTPS" && one(one(aws_lb_listener.http.default_action).redirect).port == "443" && one(one(aws_lb_listener.http.default_action).redirect).status_code == "HTTP_301" && one(one(aws_lb_listener.http.default_action).redirect).host == var.domain_name && one(one(aws_lb_listener.http.default_action).redirect).path == "/#{path}" && one(one(aws_lb_listener.http.default_action).redirect).query == "#{query}"
    error_message = "HTTP must redirect to the canonical HTTPS hostname while preserving path/query, never forward application traffic."
  }
}

run "alias_targets_new_alb" {
  command = plan

  assert {
    condition     = aws_route53_record.application.zone_id == var.hosted_zone.id && aws_route53_record.application.name == var.domain_name && aws_route53_record.application.type == "A" && !aws_route53_record.application.allow_overwrite && one(aws_route53_record.application.alias).name == aws_lb.this.dns_name && one(aws_route53_record.application.alias).zone_id == aws_lb.this.zone_id && one(aws_route53_record.application.alias).zone_id != var.hosted_zone.id && one(aws_route53_record.application.alias).evaluate_target_health
    error_message = "The application alias must point to this ALB and its canonical zone without overwriting unrelated DNS."
  }
}

run "external_access_log_bucket" {
  command = plan
  variables {
    access_log_bucket = "fictional-approved-log-bucket"
  }

  assert {
    condition     = output.access_logging_enabled && one(aws_lb.this.access_logs).enabled && one(aws_lb.this.access_logs).bucket == "fictional-approved-log-bucket" && one(aws_lb.this.access_logs).prefix == var.name
    error_message = "Optional access logs must use only the explicitly selected bucket and prefix."
  }
}

run "single_subnet_rejected" {
  command = plan
  variables {
    subnet_ids = { public-a = "subnet-0123456789abcdef0" }
  }
  expect_failures = [var.subnet_ids]
}

run "cross_region_certificate_rejected" {
  command = plan
  variables {
    certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
  }
  expect_failures = [var.certificate_arn]
}

run "private_zone_rejected" {
  command = plan
  variables {
    hosted_zone = { id = "Z0123456789ABCDEF", name = "example.test.", private_zone = true }
  }
  expect_failures = [var.hosted_zone]
}

run "unrelated_zone_rejected" {
  command = plan
  variables {
    hosted_zone = { id = "Z0123456789ABCDEF", name = "other.test.", private_zone = false }
  }
  expect_failures = [var.hosted_zone]
}

run "managed_log_bucket_security" {
  command = plan
  assert {
    condition     = aws_s3_bucket_public_access_block.access_logs[0].block_public_acls && aws_s3_bucket_public_access_block.access_logs[0].block_public_policy && aws_s3_bucket_public_access_block.access_logs[0].ignore_public_acls && aws_s3_bucket_public_access_block.access_logs[0].restrict_public_buckets && !aws_s3_bucket.access_logs[0].force_destroy
    error_message = "Logs must stay private and must not be automatically emptied on destroy."
  }
  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.access_logs[0].rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256" && one(aws_s3_bucket_versioning.access_logs[0].versioning_configuration).status == "Enabled"
    error_message = "ALB logs require SSE-S3 and versioning."
  }
  assert {
    condition     = jsondecode(aws_s3_bucket_policy.access_logs[0].policy).Statement[0].Resource == "arn:aws:s3:::canopyops-test-alb-logs-123456789012/canopyops-test/AWSLogs/123456789012/*" && jsondecode(aws_s3_bucket_policy.access_logs[0].policy).Statement[0].Principal.Service == "logdelivery.elasticloadbalancing.amazonaws.com" && jsondecode(aws_s3_bucket_policy.access_logs[0].policy).Statement[0].Condition.ArnLike["aws:SourceArn"] == "arn:aws:elasticloadbalancing:eu-west-2:123456789012:loadbalancer/*"
    error_message = "Log delivery must use only the intended account, region and object path."
  }
}