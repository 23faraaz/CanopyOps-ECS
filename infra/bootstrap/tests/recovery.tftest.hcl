mock_provider "aws" {
  override_during = plan

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:eu-west-2:123456789012:key/00000000-0000-0000-0000-000000000000"
      key_id = "00000000-0000-0000-0000-000000000000"
    }
  }
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::fictional-state-bucket"
      id  = "fictional-state-bucket"
    }
  }
}

variables {
  state_bucket_name              = "fictional-state-bucket"
  aws_account_id                 = "123456789012"
  state_kms_admin_principal_arns = ["arn:aws:iam::123456789012:role/BootstrapOperator"]
}

run "private_versioned_default" {
  command = plan

  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled" && !aws_s3_bucket.state.force_destroy
    error_message = "Historical state must be retained and forced bucket deletion disabled."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.state.block_public_acls && aws_s3_bucket_public_access_block.state.block_public_policy && aws_s3_bucket_public_access_block.state.ignore_public_acls && aws_s3_bucket_public_access_block.state.restrict_public_buckets
    error_message = "All public-access protections must remain enabled."
  }

  assert {
    condition     = length(jsondecode(aws_s3_bucket_policy.state.policy).Statement) == 1 && jsondecode(aws_s3_bucket_policy.state.policy).Statement[0].Effect == "Deny" && jsondecode(aws_s3_bucket_policy.state.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"
    error_message = "Default policy must deny HTTP without granting recovery access to anyone."
  }
}

run "recovery_is_scoped" {
  command = plan

  variables {
    state_recovery_role_arns = ["arn:aws:iam::123456789012:role/StateRecovery"]
    state_keys               = ["application/terraform.tfstate"]
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3_bucket_policy.state.policy).Statement :
      statement.Effect != "Allow" || statement.Principal.AWS == ["arn:aws:iam::123456789012:role/StateRecovery"]
    ])
    error_message = "Only the nominated role may receive recovery grants."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3_bucket_policy.state.policy).Statement :
      statement.Sid != "AllowRecoveryCopyAsNewVersion" || (toset(statement.Action) == toset(["s3:GetObjectVersion", "s3:PutObject"]) && statement.Resource == ["arn:aws:s3:::fictional-state-bucket/application/terraform.tfstate"])
    ]) && length(jsondecode(aws_s3_bucket_policy.state.policy).Statement) == 4
    error_message = "Recovery must copy exact state keys without permanent version-deletion permissions."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3_bucket_policy.state.policy).Statement :
      statement.Sid != "AllowRecoveryVersionListing" || statement.Condition.StringEquals["s3:prefix"] == ["application/terraform.tfstate"]
    ])
    error_message = "Version listing must be scoped to the selected state keys."
  }
}

run "wildcard_principal_rejected" {
  command = plan

  variables {
    state_recovery_role_arns = ["arn:aws:iam::123456789012:role/*"]
  }
  expect_failures = [var.state_recovery_role_arns]
}

run "wildcard_state_key_rejected" {
  command = plan

  variables {
    state_keys = ["*/terraform.tfstate"]
  }
  expect_failures = [var.state_keys]
}

run "kms_rotation_and_scoped_use" {
  command = plan
  variables {
    state_kms_role_arns = ["arn:aws:iam::123456789012:role/TerraformPlan"]
  }
  assert {
    condition     = aws_kms_key.state.enable_key_rotation && aws_kms_key.state.deletion_window_in_days == 30 && one(one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms" && one(one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default).kms_master_key_id == aws_kms_key.state.arn && !one(aws_s3_bucket_server_side_encryption_configuration.state.rule).bucket_key_enabled
    error_message = "State must use the retained rotating CMK with object-level encryption context."
  }
  assert {
    condition     = toset(jsondecode(aws_kms_key.state.policy).Statement[2].Principal.AWS) == toset(["arn:aws:iam::123456789012:role/BootstrapOperator", "arn:aws:iam::123456789012:role/TerraformPlan"]) && jsondecode(aws_kms_key.state.policy).Statement[2].Condition.StringEquals["kms:ViaService"] == "s3.eu-west-2.amazonaws.com" && jsondecode(aws_kms_key.state.policy).Statement[2].Condition.StringEquals["kms:CallerAccount"] == "123456789012" && toset(jsondecode(aws_kms_key.state.policy).Statement[2].Action) == toset(["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey"])
    error_message = "Only named roles may use the key through regional S3 in this account."
  }
  assert {
    condition = toset(jsondecode(aws_kms_key.state.policy).Statement[2].Condition.StringLike["kms:EncryptionContext:aws:s3:arn"]) == toset([
      "arn:aws:s3:::fictional-state-bucket/application/terraform.tfstate",
      "arn:aws:s3:::fictional-state-bucket/bootstrap/terraform.tfstate",
      "arn:aws:s3:::fictional-state-bucket/registry/terraform.tfstate",
      "arn:aws:s3:::fictional-state-bucket/application/terraform.tfstate.tflock",
      "arn:aws:s3:::fictional-state-bucket/bootstrap/terraform.tfstate.tflock",
      "arn:aws:s3:::fictional-state-bucket/registry/terraform.tfstate.tflock",
      "arn:aws:s3:::fictional-state-bucket/ci-plans/*"
    ])
    error_message = "KMS context must cover only state, locks and private CI plans, not arbitrary buckets/objects."
  }
}

run "enforce_kms_after_migration" {
  command = plan
  variables { enforce_state_kms_writes = true }
  assert {
    condition     = length(jsondecode(aws_s3_bucket_policy.state.policy).Statement) == 3 && jsondecode(aws_s3_bucket_policy.state.policy).Statement[1].Condition.StringNotEqualsIfExists["s3:x-amz-server-side-encryption"] == "aws:kms" && jsondecode(aws_s3_bucket_policy.state.policy).Statement[2].Condition.StringNotEqualsIfExists["s3:x-amz-server-side-encryption-aws-kms-key-id"] == aws_kms_key.state.arn
    error_message = "After migration, reject missing/non-KMS headers and any other key."
  }
}

run "missing_key_administrator_rejected" {
  command = plan
  variables { state_kms_admin_principal_arns = [] }
  expect_failures = [var.state_kms_admin_principal_arns]
}

run "cross_account_key_user_rejected" {
  command = plan
  variables { state_kms_role_arns = ["arn:aws:iam::999999999999:role/OtherAccount"] }
  expect_failures = [var.state_kms_role_arns]
}
run "cross_account_recovery_role_rejected" {
  command = plan
  variables { state_recovery_role_arns = ["arn:aws:iam::999999999999:role/OtherRecovery"] }
  expect_failures = [var.state_recovery_role_arns]
}
run "named_iam_user_can_administer_key" {
  command = plan
  variables {
    state_kms_admin_principal_arns = ["arn:aws:iam::123456789012:user/BootstrapOperator"]
  }
  assert {
    condition     = jsondecode(aws_kms_key.state.policy).Statement[1].Principal.AWS == ["arn:aws:iam::123456789012:user/BootstrapOperator"] && jsondecode(aws_kms_key.state.policy).Statement[2].Principal.AWS == ["arn:aws:iam::123456789012:user/BootstrapOperator"]
    error_message = "The explicit IAM operator user must be able to administer the key and use it through S3."
  }
}

run "temporary_sts_administrator_rejected" {
  command = plan
  variables {
    state_kms_admin_principal_arns = ["arn:aws:sts::123456789012:assumed-role/BootstrapOperator/session"]
  }
  expect_failures = [var.state_kms_admin_principal_arns]
}