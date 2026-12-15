module "vpc" {
  source = "./modules/vpc"

  name           = var.name_prefix
  vpc_cidr       = var.vpc_cidr
  subnet_newbits = var.subnet_newbits
  subnets        = var.subnets
  tags           = var.tags
}

module "security" {
  source = "./modules/security"

  name   = var.name_prefix
  vpc_id = module.vpc.vpc_id
  tags   = var.tags
}

module "database" {
  source = "./modules/database"

  name                      = var.name_prefix
  subnet_ids                = module.vpc.database_subnet_ids
  security_group_id         = module.security.security_group_ids["postgres"]
  engine_version            = var.database_engine_version
  instance_class            = var.database_instance_class
  allocated_storage         = var.database_allocated_storage
  multi_az                  = var.database_multi_az
  deletion_protection       = var.database_deletion_protection
  final_snapshot_identifier = var.database_final_snapshot_identifier
  tags                      = var.tags
}

data "aws_route53_zone" "application" {
  zone_id      = var.hosted_zone_id
  private_zone = false
}

locals {
  application_hosted_zone = {
    id           = data.aws_route53_zone.application.zone_id
    name         = data.aws_route53_zone.application.name
    private_zone = data.aws_route53_zone.application.private_zone
  }
}

module "acm" {
  source = "./modules/acm"

  domain_name = var.domain_name
  hosted_zone = local.application_hosted_zone
  tags        = var.tags
}

module "alb" {
  source = "./modules/alb"

  name                = var.name_prefix
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.public_subnet_ids
  security_group_id   = module.security.security_group_ids["alb"]
  aws_region          = var.aws_region
  certificate_arn     = module.acm.certificate_arn
  domain_name         = var.domain_name
  hosted_zone         = local.application_hosted_zone
  deletion_protection = var.alb_deletion_protection
  aws_account_id      = var.aws_account_id
  access_log_bucket   = var.alb_access_log_bucket
  log_force_destroy   = var.alb_log_force_destroy
  tags                = var.tags
}

data "aws_ecr_repository" "application" {
  name = var.ecr_repository_name
}

module "ecs" {
  source = "./modules/ecs"

  name           = var.name_prefix
  aws_region     = var.aws_region
  aws_account_id = var.aws_account_id
  repository = {
    arn = data.aws_ecr_repository.application.arn
    url = data.aws_ecr_repository.application.repository_url
  }
  image_digest = var.application_image_digest
  database = {
    address             = module.database.address
    port                = module.database.port
    database_name       = module.database.database_name
    master_secret_arn   = module.database.master_secret_arn
    runtime_secret_arns = module.database.runtime_secret_arns
  }
  subnet_ids                 = module.vpc.public_subnet_ids
  security_group_id          = module.security.security_group_ids["application"]
  target_group_arn           = module.alb.target_group_arn
  enable_bootstrap_task      = var.enable_database_bootstrap
  api_desired_count          = var.api_desired_count
  database_initialized       = var.database_initialized
  runtime_secrets_ready      = var.runtime_secrets_ready
  generator_cycles           = var.generator_cycles
  generator_interval_seconds = var.generator_interval_seconds
  tags                       = var.tags
}
