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

module "acm" {
  source = "./modules/acm"

  domain_name = var.domain_name
  hosted_zone = {
    id           = data.aws_route53_zone.application.zone_id
    name         = data.aws_route53_zone.application.name
    private_zone = data.aws_route53_zone.application.private_zone
  }
  tags = var.tags
}
