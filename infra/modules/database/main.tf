locals {
  identifier                = "${var.name}-postgres"
  final_snapshot_identifier = coalesce(var.final_snapshot_identifier, "${var.name}-postgres-final")
  runtime_users             = toset(["reader", "writer"])
  log_exports               = toset(["postgresql", "upgrade"])
}

resource "aws_db_subnet_group" "this" {
  name        = "${var.name}-db-subnets"
  description = "Isolated PostgreSQL subnets across at least two Availability Zones"
  subnet_ids  = values(var.subnet_ids)

  tags = merge(var.tags, { Name = "${var.name}-db-subnets" })
}

resource "aws_db_parameter_group" "this" {
  name_prefix = "${var.name}-postgres17-"
  family      = "postgres17"
  description = "PostgreSQL 17 with mandatory encrypted connections"

  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }

  parameter {
    name         = "log_statement"
    value        = "none"
    apply_method = "immediate"
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(var.tags, { Name = "${var.name}-postgres17" })
}

resource "aws_cloudwatch_log_group" "database" {
  for_each = local.log_exports

  name              = "/aws/rds/instance/${local.identifier}/${each.key}"
  retention_in_days = 7

  tags = merge(var.tags, { Name = "${local.identifier}-${each.key}" })
}

resource "aws_db_instance" "this" {
  identifier                          = local.identifier
  engine                              = "postgres"
  engine_version                      = var.engine_version
  engine_lifecycle_support            = "open-source-rds-extended-support-disabled"
  instance_class                      = var.instance_class
  db_name                             = "canopy"
  username                            = "postgres"
  manage_master_user_password         = true
  port                                = 5432
  db_subnet_group_name                = aws_db_subnet_group.this.name
  vpc_security_group_ids              = [var.security_group_id]
  parameter_group_name                = aws_db_parameter_group.this.name
  publicly_accessible                 = false
  multi_az                            = var.multi_az
  allocated_storage                   = var.allocated_storage
  max_allocated_storage               = 0
  storage_type                        = "gp3"
  storage_encrypted                   = true
  backup_retention_period             = 7
  copy_tags_to_snapshot               = true
  deletion_protection                 = var.deletion_protection
  skip_final_snapshot                 = false
  final_snapshot_identifier           = local.final_snapshot_identifier
  delete_automated_backups            = true
  auto_minor_version_upgrade          = true
  allow_major_version_upgrade         = false
  apply_immediately                   = false
  enabled_cloudwatch_logs_exports     = sort(tolist(local.log_exports))
  iam_database_authentication_enabled = false

  timeouts {
    create = "60m"
    update = "60m"
    delete = "60m"
  }

  tags = merge(var.tags, { Name = local.identifier })

  depends_on = [aws_cloudwatch_log_group.database]
}

# Containers only: no password generator, secret version or secret-value data source.
resource "aws_secretsmanager_secret" "runtime" {
  for_each = local.runtime_users

  name                    = "${var.name}/runtime/${each.key}"
  description             = "Restricted PostgreSQL ${each.key} credentials; populate outside Terraform"
  recovery_window_in_days = 7

  tags = merge(var.tags, { Name = "${var.name}-runtime-${each.key}" })
}
