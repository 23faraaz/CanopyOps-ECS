locals {
  # Only these three application roles can be managed by CI.
  ci_managed_ecs_roles = {
    task = {
      role_arn     = "arn:aws:iam::${var.aws_account_id}:role/canopyops-ecsv1-task"
      boundary_arn = aws_iam_policy.task_boundary.arn
    }

    api = {
      role_arn     = "arn:aws:iam::${var.aws_account_id}:role/canopyops-ecsv1-api-execution"
      boundary_arn = aws_iam_policy.execution_boundary["api"].arn
    }

    writer = {
      role_arn     = "arn:aws:iam::${var.aws_account_id}:role/canopyops-ecsv1-writer-execution"
      boundary_arn = aws_iam_policy.execution_boundary["writer"].arn
    }
  }

  ci_managed_ecs_role_arns = [
    for role in local.ci_managed_ecs_roles : role.role_arn
  ]
}

# Allow deployment to manage approved application roles only.
resource "aws_iam_role_policy" "terraform_deploy_iam" {
  name = "terraform-deploy-iam-management"
  role = aws_iam_role.terraform_ci["deploy"].name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = concat(
      [
        # Each role must be created with its corresponding boundary.
        for name, config in local.ci_managed_ecs_roles : {
          Sid    = "CreateBoundedRole${title(name)}"
          Effect = "Allow"

          Action = [
            "iam:CreateRole",
            "iam:PutRolePermissionsBoundary"
          ]

          Resource = config.role_arn

          Condition = {
            StringEquals = {
              "iam:PermissionsBoundary" = config.boundary_arn
            }
          }
        }
      ],
      [
        {
          # Manage inline policies on approved, bounded roles.
          Sid    = "ManageApplicationRolePolicies"
          Effect = "Allow"

          Action = [
            "iam:PutRolePolicy",
            "iam:DeleteRolePolicy",
            "iam:TagRole",
            "iam:UntagRole"
          ]

          Resource = local.ci_managed_ecs_role_arns
        },
        {
          # Pass only approved application roles to ECS tasks.
          Sid      = "PassRolesToECS"
          Effect   = "Allow"
          Action   = ["iam:PassRole"]
          Resource = local.ci_managed_ecs_role_arns

          Condition = {
            StringEquals = {
              "iam:PassedToService" = "ecs-tasks.amazonaws.com"
            }
          }
        }
      ]
    )
  })
}

# Allow destruction to remove only application IAM roles.
resource "aws_iam_role_policy" "terraform_destroy_iam" {
  name = "terraform-destroy-iam-management"
  role = aws_iam_role.terraform_ci["destroy"].name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Sid    = "DeleteApplicationRoles"
      Effect = "Allow"

      Action = [
        "iam:DeleteRolePolicy",
        "iam:DeleteRole"
      ]

      Resource = local.ci_managed_ecs_role_arns
    }]
  })
}

# Explicitly prevent all Terraform CI roles from removing
# boundaries or changing the retained boundary policies.
resource "aws_iam_role_policy" "terraform_boundary_guardrails" {
  for_each = aws_iam_role.terraform_ci

  name = "terraform-boundary-guardrails"
  role = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "PreventBoundaryRemoval"
        Effect   = "Deny"
        Action   = ["iam:DeleteRolePermissionsBoundary"]
        Resource = "*"
      },
      {
        Sid    = "ProtectRetainedBoundaryPolicies"
        Effect = "Deny"

        Action = [
          "iam:CreatePolicyVersion",
          "iam:SetDefaultPolicyVersion",
          "iam:DeletePolicyVersion",
          "iam:DeletePolicy"
        ]

        Resource = [
          aws_iam_policy.task_boundary.arn,
          aws_iam_policy.execution_boundary["api"].arn,
          aws_iam_policy.execution_boundary["writer"].arn
        ]
      }
    ]
  })
}
