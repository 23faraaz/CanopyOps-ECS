resource "aws_s3_bucket_lifecycle_configuration" "private_plans" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-private-terraform-plans"
    status = "Enabled"

    filter {
      prefix = "ci-plans/"
    }

    expiration {
      days = 1
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }
  }

  rule {
    id     = "remove-expired-plan-delete-markers"
    status = "Enabled"

    filter {
      prefix = "ci-plans/"
    }

    expiration {
      expired_object_delete_marker = true
    }
  }
}
