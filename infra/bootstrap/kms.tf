locals {
  # Named administrators and recovery operators also need S3-mediated key use.
  kms_user_principal_arns = sort(tolist(setunion(var.state_kms_admin_principal_arns, var.state_kms_role_arns, var.state_recovery_role_arns)))
  kms_object_arns = concat(
    local.state_object_arns,
    [for key in sort(tolist(var.state_keys)) : "${aws_s3_bucket.state.arn}/${key}.tflock"],
    ["${aws_s3_bucket.state.arn}/ci-plans/*"]
  )
}

resource "aws_kms_key" "state" {
  description             = "Terraform state and private CI plans for ${var.state_bucket_name}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = merge(var.tags, { Name = "${var.state_bucket_name}-kms" })

  # Keep the key with retained state, not the application teardown.
  lifecycle {
    prevent_destroy = true
  }

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Account recovery can repair key policy without granting everyone data access.
        Sid       = "AccountPolicyRecovery"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }
        Action    = ["kms:DescribeKey", "kms:GetKeyPolicy", "kms:PutKeyPolicy"]
        Resource  = "*"
      },
      {
        # Explicit same-account IAM user/role ARNs; never temporary STS session ARNs.
        Sid       = "NamedKeyAdministrators"
        Effect    = "Allow"
        Principal = { AWS = sort(tolist(var.state_kms_admin_principal_arns)) }
        Action = [
          "kms:DescribeKey", "kms:GetKeyPolicy", "kms:PutKeyPolicy", "kms:UpdateKeyDescription",
          "kms:EnableKeyRotation", "kms:GetKeyRotationStatus", "kms:ListResourceTags",
          "kms:TagResource", "kms:UntagResource", "kms:CreateAlias", "kms:UpdateAlias"
        ]
        Resource = "*"
      },
      {
        # Resource "*" means this key in a key policy, not all keys in the account.
        Sid       = "UseOnlyThroughStateBucket"
        Effect    = "Allow"
        Principal = { AWS = local.kms_user_principal_arns }
        Action    = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = "*"
        Condition = {
          StringEquals = {
            "kms:CallerAccount" = var.aws_account_id
            "kms:ViaService"    = "s3.${var.aws_region}.amazonaws.com"
          }
          StringLike = { "kms:EncryptionContext:aws:s3:arn" = local.kms_object_arns }
        }
      },
      {
        # Metadata reads need no encryption, administration or deletion permission.
        Sid       = "InspectRetainedStateKey"
        Effect    = "Allow"
        Principal = { AWS = local.kms_user_principal_arns }
        Action    = ["kms:DescribeKey", "kms:GetKeyRotationStatus"]
        Resource  = "*"
      }
    ]
  })
}

resource "aws_kms_alias" "state" {
  name          = "alias/${replace(var.state_bucket_name, ".", "-")}-state"
  target_key_id = aws_kms_key.state.key_id
}
locals {
  # Two-phase migration: enforce explicit KMS headers only after backend reconfiguration.
  kms_enforcement_statements = [for statement in [
    {
      Sid       = "DenyNonKMSWrites"
      Effect    = "Deny"
      Principal = "*"
      Action    = ["s3:PutObject"]
      Resource  = ["${aws_s3_bucket.state.arn}/*"]
      Condition = { StringNotEqualsIfExists = { "s3:x-amz-server-side-encryption" = "aws:kms" } }
    },
    {
      Sid       = "DenyOtherKMSKeys"
      Effect    = "Deny"
      Principal = "*"
      Action    = ["s3:PutObject"]
      Resource  = ["${aws_s3_bucket.state.arn}/*"]
      Condition = { StringNotEqualsIfExists = { "s3:x-amz-server-side-encryption-aws-kms-key-id" = aws_kms_key.state.arn } }
    }
  ] : statement if var.enforce_state_kms_writes]
}
