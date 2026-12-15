locals {
  manage_access_log_bucket = var.access_log_bucket == null
  access_log_bucket_name   = var.access_log_bucket != null ? var.access_log_bucket : "${var.name}-alb-logs-${var.aws_account_id}"
}

resource "aws_s3_bucket" "access_logs" {
  count  = local.manage_access_log_bucket ? 1 : 0
  bucket = local.access_log_bucket_name
  # Leave logs protected unless teardown explicitly opts in.
  force_destroy = var.log_force_destroy
  tags          = merge(var.tags, { Name = local.access_log_bucket_name })
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  count                   = local.manage_access_log_bucket ? 1 : 0
  bucket                  = aws_s3_bucket.access_logs[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "access_logs" {
  count  = local.manage_access_log_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# ALB delivery supports SSE-S3, not SSE-KMS.
resource "aws_s3_bucket_server_side_encryption_configuration" "access_logs" {
  count  = local.manage_access_log_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "access_logs" {
  count  = local.manage_access_log_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "access_logs" {
  count      = local.manage_access_log_bucket ? 1 : 0
  bucket     = aws_s3_bucket.access_logs[0].id
  depends_on = [aws_s3_bucket_versioning.access_logs]
  rule {
    id     = "expire-demo-access-logs"
    status = "Enabled"
    filter {}
    expiration {
      days = 7
    }
    noncurrent_version_expiration {
      noncurrent_days = 7
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  rule {
    id     = "remove-expired-delete-markers"
    status = "Enabled"
    filter {}
    expiration {
      expired_object_delete_marker = true
    }
  }
}

resource "aws_s3_bucket_policy" "access_logs" {
  count  = local.manage_access_log_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowRegionalAccountALBLogDelivery"
        Effect    = "Allow"
        Principal = { Service = "logdelivery.elasticloadbalancing.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "arn:aws:s3:::${local.access_log_bucket_name}/${var.name}/AWSLogs/${var.aws_account_id}/*"
        Condition = {
          ArnLike = { "aws:SourceArn" = "arn:aws:elasticloadbalancing:${var.aws_region}:${var.aws_account_id}:loadbalancer/*" }
        }
      },
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = ["arn:aws:s3:::${local.access_log_bucket_name}", "arn:aws:s3:::${local.access_log_bucket_name}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false", "aws:PrincipalIsAWSService" = "false" } }
      }
    ]
  })
  depends_on = [aws_s3_bucket_public_access_block.access_logs, aws_s3_bucket_ownership_controls.access_logs]
}