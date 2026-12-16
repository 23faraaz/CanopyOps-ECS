resource "aws_s3_bucket" "state" {
  bucket        = var.state_bucket_name
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.state.arn
    }
    # Keep object-level encryption context so key use stays scoped to state/lock/plan paths.
    bucket_key_enabled = false
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

locals {
  state_object_arns = [for key in sort(tolist(var.state_keys)) : "${aws_s3_bucket.state.arn}/${key}"]

  recovery_statements = [for statement in [
    {
      Sid       = "AllowRecoveryVersioningCheck"
      Effect    = "Allow"
      Principal = { AWS = sort(tolist(var.state_recovery_role_arns)) }
      Action    = ["s3:GetBucketVersioning"]
      Resource  = [aws_s3_bucket.state.arn]
    },
    {
      Sid       = "AllowRecoveryVersionListing"
      Effect    = "Allow"
      Principal = { AWS = sort(tolist(var.state_recovery_role_arns)) }
      Action    = ["s3:ListBucketVersions"]
      Resource  = [aws_s3_bucket.state.arn]
      Condition = { StringEquals = { "s3:prefix" = sort(tolist(var.state_keys)) } }
    },
    {
      Sid       = "AllowRecoveryCopyAsNewVersion"
      Effect    = "Allow"
      Principal = { AWS = sort(tolist(var.state_recovery_role_arns)) }
      Action    = ["s3:GetObjectVersion", "s3:PutObject"]
      Resource  = local.state_object_arns
    }
  ] : statement if length(var.state_recovery_role_arns) > 0]
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }
    ], local.recovery_statements, local.kms_enforcement_statements)
  })

  depends_on = [aws_s3_bucket_public_access_block.state]
}
