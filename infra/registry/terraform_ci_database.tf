locals {
  ci_rds_prefix = "arn:aws:rds:${var.aws_region}:${var.aws_account_id}"

  ci_database_arn = "${local.ci_rds_prefix}:db:canopyops-ecsv1-postgres"

  ci_database_resources = [
    local.ci_database_arn,
    "${local.ci_rds_prefix}:subgrp:canopyops-ecsv1-db-subnets",
    "${local.ci_rds_prefix}:pg:canopyops-ecsv1-postgres17-*"
  ]

  ci_database_snapshot_arns = [
    "${local.ci_rds_prefix}:snapshot:canopyops-ecsv1-final-*",
    "${local.ci_rds_prefix}:snapshot:canopyops-ecsv1-postgres-final"
  ]

  ci_runtime_secret_arns = [
    for name in ["reader", "writer"] :
    "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:canopyops-ecsv1/runtime/${name}-??????"
  ]
}

# RDS and Secrets Manager deployment permissions.
resource "aws_iam_policy" "terraform_deploy_database" {
  name        = "canopyops-ecsv1-terraform-deploy-database"
  description = "Scoped database provisioning and secret container management."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "CreateApplicationDatabase"
        Effect = "Allow"

        Action = [
          "rds:CreateDBInstance"
        ]

        Resource = local.ci_database_resources
      },
      {
        Sid    = "ManageDatabaseConfiguration"
        Effect = "Allow"

        Action = [
          "rds:CreateDBSubnetGroup",
          "rds:ModifyDBSubnetGroup",
          "rds:CreateDBParameterGroup",
          "rds:ModifyDBParameterGroup",
          "rds:ResetDBParameterGroup",
          "rds:ModifyDBInstance",
          "rds:RebootDBInstance",
          "rds:AddTagsToResource",
          "rds:RemoveTagsFromResource"
        ]

        Resource = local.ci_database_resources
      },
      {
        # Parameter groups use create_before_destroy.
        Sid      = "ReplaceApplicationParameterGroups"
        Effect   = "Allow"
        Action   = ["rds:DeleteDBParameterGroup"]
        Resource = "${local.ci_rds_prefix}:pg:canopyops-ecsv1-postgres17-*"
      },
      {
        Sid    = "ManageRuntimeSecretContainers"
        Effect = "Allow"

        Action = [
          "secretsmanager:CreateSecret",
          "secretsmanager:UpdateSecret",
          "secretsmanager:TagResource",
          "secretsmanager:UntagResource"
        ]

        Resource = local.ci_runtime_secret_arns
      },
      {
        # RDS generates its own master credentials.
        # This does not grant permission to retrieve them.
        Sid    = "SupportRDSManagedCredentials"
        Effect = "Allow"

        Action = [
          "secretsmanager:CreateSecret",
          "secretsmanager:TagResource"
        ]

        Resource = "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:rds!db-*"

        Condition = {
          StringEquals = {
            "aws:CalledViaLast" = "rds.amazonaws.com"
          }
        }
      },
      {
        Sid      = "DescribeSecretsManagerEncryptionKey"
        Effect   = "Allow"
        Action   = ["kms:DescribeKey"]
        Resource = "arn:aws:kms:${var.aws_region}:${var.aws_account_id}:key/*"

        Condition = {
          "ForAnyValue:StringEquals" = {
            "kms:ResourceAliases" = "alias/aws/secretsmanager"
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_deploy_database" {
  role       = aws_iam_role.terraform_ci["deploy"].name
  policy_arn = aws_iam_policy.terraform_deploy_database.arn
}

# RDS and Secrets Manager destruction permissions.
resource "aws_iam_policy" "terraform_destroy_database" {
  name        = "canopyops-ecsv1-terraform-destroy-database"
  description = "Scoped database teardown with final snapshot retention."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "PrepareAndDeleteApplicationDatabase"
        Effect = "Allow"

        Action = [
          "rds:ModifyDBInstance",
          "rds:DeleteDBInstance",
          "rds:DeleteDBSubnetGroup",
          "rds:DeleteDBParameterGroup"
        ]

        Resource = local.ci_database_resources
      },
      {
        Sid    = "CreateFinalDatabaseSnapshot"
        Effect = "Allow"

        Action = [
          "rds:CreateDBSnapshot",
          "rds:AddTagsToResource"
        ]

        Resource = concat(
          [local.ci_database_arn],
          local.ci_database_snapshot_arns
        )
      },
      {
        Sid      = "DeleteRuntimeSecretContainers"
        Effect   = "Allow"
        Action   = ["secretsmanager:DeleteSecret"]
        Resource = local.ci_runtime_secret_arns
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_destroy_database" {
  role       = aws_iam_role.terraform_ci["destroy"].name
  policy_arn = aws_iam_policy.terraform_destroy_database.arn
}
