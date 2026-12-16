locals {
  ecs_tasks_trust = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = var.aws_account_id }
        ArnLike      = { "aws:SourceArn" = "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:*" }
      }
    }]
  })
}

# Application code uses SQL and requires no AWS API permissions.
# The retained permissions boundary prevents privilege escalation
# through additional identity-based IAM policies.
resource "aws_iam_role" "task" {
  name                 = "${var.name}-task"
  assume_role_policy   = local.ecs_tasks_trust
  permissions_boundary = "arn:aws:iam::${var.aws_account_id}:policy/${var.name}-task-boundary"

  tags = merge(var.tags, { Name = "${var.name}-task" })
}

# Separate execution roles for each ECS task.
resource "aws_iam_role" "execution" {
  for_each = local.tasks

  name               = "${var.name}-${each.key}-execution"
  assume_role_policy = local.ecs_tasks_trust

  # Apply task-specific permissions boundaries.
  # Database bootstrap remains an owner-managed operation.
  permissions_boundary = each.key == "bootstrap" ? null : "arn:aws:iam::${var.aws_account_id}:policy/${var.name}-${each.key}-execution-boundary"

  tags = merge(var.tags, { Name = "${var.name}-${each.key}-execution" })
}

resource "aws_iam_role_policy" "execution" {
  for_each = local.tasks

  name = "${var.name}-${each.key}-execution"
  role = aws_iam_role.execution[each.key].name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        # Authenticate with the ECR registry.
        Sid      = "RegistryAuthentication"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        # Pull images only from the approved ECR repository.
        Sid    = "PullExactRepository"
        Effect = "Allow"

        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]

        Resource = [var.repository.arn]
      },
      {
        # Write logs only to the task's own log streams.
        Sid    = "WriteOwnLogStreams"
        Effect = "Allow"

        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]

        Resource = [
          "${trimsuffix(aws_cloudwatch_log_group.this.arn, ":*")}:log-stream:${each.key}/${each.key}/*"
        ]
      },
      {
        # Inject only the secrets required by this task.
        Sid      = "InjectOnlyRequiredSecrets"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = sort(distinct(values(each.value.secret_arns)))
      }
    ]
  })
}