mock_provider "aws" {
  override_during = plan

  mock_resource "aws_db_instance" {
    defaults = {
      address = "fictional-postgres.example.invalid"
      master_user_secret = [{
        secret_arn    = "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional-master-abcdef"
        kms_key_id    = "fictional-managed-key"
        secret_status = "active"
      }]
    }
  }
}

variables {
  name              = "canopyops-test"
  subnet_ids        = { database-a = "subnet-0123456789abcdef0", database-b = "subnet-0123456789abcdef1" }
  security_group_id = "sg-0123456789abcdef0"
}

run "private_encrypted_managed_credentials" {
  command = plan

  assert {
    condition     = !aws_db_instance.this.publicly_accessible && aws_db_instance.this.storage_encrypted && aws_db_instance.this.vpc_security_group_ids == toset([var.security_group_id]) && aws_db_instance.this.port == 5432 && aws_db_instance.this.db_name == "canopy"
    error_message = "PostgreSQL must remain private, encrypted and attached only to the intended database group."
  }

  assert {
    condition     = aws_db_instance.this.manage_master_user_password && aws_db_instance.this.password == null && aws_db_instance.this.username == "postgres" && output.master_secret_arn == "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional-master-abcdef"
    error_message = "RDS must manage the master password; outputs may expose only its secret identifier."
  }

  assert {
    condition     = anytrue([for parameter in aws_db_parameter_group.this.parameter : parameter.name == "rds.force_ssl" && parameter.value == "1"]) && aws_db_parameter_group.this.family == "postgres17"
    error_message = "The PostgreSQL parameter group must enforce TLS."
  }
}

run "recovery_and_cost_defaults" {
  command = plan

  assert {
    condition     = aws_db_instance.this.deletion_protection && !aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.final_snapshot_identifier == "canopyops-test-postgres-final" && aws_db_instance.this.backup_retention_period == 7
    error_message = "Deletion protection, recoverable backups and a final snapshot must remain enabled."
  }

  assert {
    condition     = !aws_db_instance.this.multi_az && aws_db_instance.this.instance_class == "db.t4g.micro" && aws_db_instance.this.allocated_storage == 20 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.max_allocated_storage == 0 && !aws_db_instance.this.allow_major_version_upgrade
    error_message = "Default sizing must match the bounded Single-AZ rehearsal, without automatic storage growth or major upgrades."
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.database) == 2 && alltrue([for group in aws_cloudwatch_log_group.database : group.retention_in_days == 7]) && toset(aws_db_instance.this.enabled_cloudwatch_logs_exports) == toset(["postgresql", "upgrade"])
    error_message = "RDS logs must have explicit bounded retention and the intended exports."
  }
}

run "separate_runtime_secret_containers" {
  command = plan

  assert {
    condition     = toset(keys(aws_secretsmanager_secret.runtime)) == toset(["reader", "writer"]) && aws_secretsmanager_secret.runtime["reader"].name == "canopyops-test/runtime/reader" && aws_secretsmanager_secret.runtime["writer"].name == "canopyops-test/runtime/writer" && alltrue([for secret in aws_secretsmanager_secret.runtime : secret.recovery_window_in_days == 7])
    error_message = "Create distinct reader/writer containers with recovery windows, avoiding the old secret names."
  }
}

run "single_subnet_rejected" {
  command = plan
  variables {
    subnet_ids = { database-a = "subnet-0123456789abcdef0" }
  }
  expect_failures = [var.subnet_ids]
}

run "invalid_security_group_rejected" {
  command = plan
  variables {
    security_group_id = "not-a-security-group"
  }
  expect_failures = [var.security_group_id]
}

run "unreviewed_major_upgrade_rejected" {
  command = plan
  variables {
    engine_version = "18.1"
  }
  expect_failures = [var.engine_version]
}

run "invalid_snapshot_name_rejected" {
  command = plan
  variables {
    final_snapshot_identifier = "invalid--snapshot"
  }
  expect_failures = [var.final_snapshot_identifier]
}
