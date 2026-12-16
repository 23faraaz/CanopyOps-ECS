locals {
  ci_ecs_cluster_arn = "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:cluster/canopyops-ecsv1"

  ci_ecs_service_arn = "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:service/canopyops-ecsv1/canopyops-ecsv1-api"

  ci_ecs_task_definition_arns = [
    "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:task-definition/canopyops-ecsv1-api:*",
    "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:task-definition/canopyops-ecsv1-writer:*"
  ]
}

# Application ECS deployment permissions.
resource "aws_iam_role_policy" "terraform_deploy_ecs" {
  name = "terraform-deploy-ecs"
  role = aws_iam_role.terraform_ci["deploy"].name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ManageApplicationCluster"
        Effect = "Allow"

        Action = [
          "ecs:CreateCluster",
          "ecs:UpdateCluster",
          "ecs:UpdateClusterSettings",
          "ecs:PutClusterCapacityProviders"
        ]

        Resource = local.ci_ecs_cluster_arn
      },
      {
        Sid    = "ManageApplicationService"
        Effect = "Allow"

        Action = [
          "ecs:CreateService",
          "ecs:UpdateService"
        ]

        Resource = local.ci_ecs_service_arn
      },
      {
        Sid      = "RegisterTaskDefinitions"
        Effect   = "Allow"
        Action   = ["ecs:RegisterTaskDefinition"]
        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      },
      {
        Sid      = "DeregisterApplicationTaskDefinitions"
        Effect   = "Allow"
        Action   = ["ecs:DeregisterTaskDefinition"]
        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      },
      {
        Sid    = "ManageApplicationTags"
        Effect = "Allow"

        Action = [
          "ecs:TagResource",
          "ecs:UntagResource"
        ]

        Resource = concat(
          [
            local.ci_ecs_cluster_arn,
            local.ci_ecs_service_arn
          ],
          local.ci_ecs_task_definition_arns
        )
      }
    ]
  })
}

# Application ECS teardown permissions.
resource "aws_iam_role_policy" "terraform_destroy_ecs" {
  name = "terraform-destroy-ecs"
  role = aws_iam_role.terraform_ci["destroy"].name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "StopAndDeleteApplicationService"
        Effect = "Allow"

        Action = [
          "ecs:UpdateService",
          "ecs:DeleteService"
        ]

        Resource = local.ci_ecs_service_arn
      },
      {
        Sid      = "DeleteApplicationCluster"
        Effect   = "Allow"
        Action   = ["ecs:DeleteCluster"]
        Resource = local.ci_ecs_cluster_arn
      },
      {
        Sid      = "DeregisterTaskDefinitions"
        Effect   = "Allow"
        Action   = ["ecs:DeregisterTaskDefinition"]
        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      }
    ]
  })
}
