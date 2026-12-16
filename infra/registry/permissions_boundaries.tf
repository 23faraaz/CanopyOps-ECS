locals {
  execution_boundary_secrets = {
    api    = "reader"
    writer = "writer"
  }
}

# Application code requires no AWS API permissions.
resource "aws_iam_policy" "task_boundary" {
  name        = "canopyops-ecsv1-task-boundary"
  description = "Prevent application tasks from accessing AWS APIs."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Sid      = "DenyAWSAPIAccess"
      Effect   = "Deny"
      Action   = "*"
      Resource = "*"
    }]
  })

  lifecycle {
    prevent_destroy = true
  }
}

# Separate maximum permissions for API and writer execution roles.
resource "aws_iam_policy" "execution_boundary" {
  for_each = local.execution_boundary_secrets

  name        = "canopyops-ecsv1-${each.key}-execution-boundary"
  description = "Maximum permissions for the ${each.key} ECS execution role."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "RegistryAuthentication"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "PullApplicationImage"
        Effect = "Allow"

        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]

        Resource = module.ecr.repository_arn
      },
      {
        Sid    = "WriteOwnLogStreams"
        Effect = "Allow"

        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]

        Resource = "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/ecs/canopyops-ecsv1:log-stream:${each.key}/${each.key}/*"
      },
      {
        Sid      = "ReadOwnDatabaseSecret"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:canopyops-ecsv1/runtime/${each.value}-??????"
      }
    ]
  })

  lifecycle {
    prevent_destroy = true
  }
}
