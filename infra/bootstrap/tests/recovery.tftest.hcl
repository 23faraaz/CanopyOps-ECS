mock_provider "aws" {
  override_during = plan

  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::fictional-state-bucket"
      id  = "fictional-state-bucket"
    }
  }
}

variables {
  state_bucket_name = "fictional-state-bucket"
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
