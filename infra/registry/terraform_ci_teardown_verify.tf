# Read-only checks before/after teardown. No foundation write permission is added.
resource "aws_iam_role_policy" "terraform_destroy_verification" {
  name = "terraform-destroy-verification"
  role = aws_iam_role.terraform_ci["destroy"].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "InspectRetainedStateBucket"
        Effect   = "Allow"
        Action   = ["s3:GetBucketVersioning", "s3:GetEncryptionConfiguration", "s3:GetBucketPublicAccessBlock"]
        Resource = local.ci_state_bucket_arn
      },
      {
        # Direct key metadata reads are separate from the existing S3-only key use.
        Sid      = "InspectRetainedStateKey"
        Effect   = "Allow"
        Action   = ["kms:DescribeKey", "kms:GetKeyRotationStatus"]
        Resource = var.state_kms_key_arn
      },
      {
        Sid      = "InspectRetainedOIDCProvider"
        Effect   = "Allow"
        Action   = ["iam:GetOpenIDConnectProvider"]
        Resource = local.github_provider_arn
      },
      {
        Sid      = "InspectRetainedCIRoles"
        Effect   = "Allow"
        Action   = ["iam:GetRole"]
        Resource = concat([aws_iam_role.ecr_publish.arn], [for role in aws_iam_role.terraform_ci : role.arn])
      },
      {
        # ListTasks requires wildcard Resource; the cluster condition limits discovery.
        Sid      = "CheckNoApplicationTasksRemain"
        Effect   = "Allow"
        Action   = ["ecs:ListTasks"]
        Resource = "*"
        Condition = {
          ArnEquals    = { "ecs:cluster" = local.ci_ecs_cluster_arn }
          StringEquals = { "aws:RequestedRegion" = var.aws_region }
        }
      }
    ]
  })
}
