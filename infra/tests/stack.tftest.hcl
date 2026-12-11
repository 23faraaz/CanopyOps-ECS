mock_provider "aws" {
  override_during = plan

  mock_data "aws_route53_zone" {
    defaults = { name = "example.test." }
  }
  mock_data "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:eu-west-2:123456789012:repository/fictional/api"
      repository_url = "123456789012.dkr.ecr.eu-west-2.amazonaws.com/fictional/api"
    }
  }
  mock_resource "aws_vpc" {
    defaults = { id = "vpc-0123456789abcdef0" }
  }
  mock_resource "aws_security_group" {
    defaults = { id = "sg-0123456789abcdef0" }
  }
  mock_resource "aws_db_instance" {
    defaults = {
      address = "canopyops-ecsv1-postgres.fictional.eu-west-2.rds.amazonaws.com"
      master_user_secret = [{
        secret_arn    = "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional/master-abcdef"
        kms_key_id    = "fictional-managed-key"
        secret_status = "active"
      }]
    }
  }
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
  mock_resource "aws_lb" {
    defaults = {
      arn      = "arn:aws:elasticloadbalancing:eu-west-2:123456789012:loadbalancer/app/fictional/0123456789abcdef"
      dns_name = "fictional.eu-west-2.elb.amazonaws.com"
      zone_id  = "Z35SXDOTRQ7X7K"
    }
  }
  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:eu-west-2:123456789012:targetgroup/fictional/0123456789abcdef" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/fictional" }
  }
  mock_resource "aws_ecs_cluster" {
    defaults = { arn = "arn:aws:ecs:eu-west-2:123456789012:cluster/canopyops-ecsv1" }
  }
  mock_resource "aws_ecs_task_definition" {
    defaults = { arn = "arn:aws:ecs:eu-west-2:123456789012:task-definition/fictional:1" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-2:123456789012:log-group:/ecs/canopyops-ecsv1" }
  }
  override_resource {
    target = module.vpc.aws_subnet.this["public-a"]
    values = { id = "subnet-0123456789abcdef0" }
  }
  override_resource {
    target = module.vpc.aws_subnet.this["public-b"]
    values = { id = "subnet-0123456789abcdef1" }
  }
  override_resource {
    target = module.vpc.aws_subnet.this["database-a"]
    values = { id = "subnet-0123456789abcdef2" }
  }
  override_resource {
    target = module.vpc.aws_subnet.this["database-b"]
    values = { id = "subnet-0123456789abcdef3" }
  }
  override_resource {
    target = module.database.aws_secretsmanager_secret.runtime["reader"]
    values = { arn = "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional/reader-abcdef" }
  }
  override_resource {
    target = module.database.aws_secretsmanager_secret.runtime["writer"]
    values = { arn = "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional/writer-abcdef" }
  }
}

variables {
  aws_account_id           = "123456789012"
  domain_name              = "tm.example.test"
  hosted_zone_id           = "Z0123456789ABCDEF"
  ecr_repository_name      = "fictional/api"
  application_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
}

run "complete_stack_stays_stopped" {
  command = plan

  assert {
    condition     = output.ecs.api_desired_count == 0 && output.ecs.cluster_name == "canopyops-ecsv1" && toset(keys(output.ecs.task_definition_arns)) == toset(["api", "writer", "bootstrap"]) && output.ecs.image_uri == "123456789012.dkr.ecr.eu-west-2.amazonaws.com/fictional/api@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    error_message = "The full first-deployment graph must stay stopped and retain the expected image/task definitions."
  }

  assert {
    condition     = output.application_url == "https://tm.example.test" && output.database.database_name == "canopy" && output.database.port == 5432 && toset(keys(output.database.runtime_secret_arns)) == toset(["reader", "writer"])
    error_message = "Root wiring must preserve the HTTPS hostname and separate database secret identifiers."
  }
}
