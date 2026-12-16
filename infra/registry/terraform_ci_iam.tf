locals {
  # Preserve the exact GitHub repository identity.
  github_repository_subject = trimsuffix(
    var.github_oidc_subject,
    ":ref:refs/heads/main"
  )

  # Restrict OIDC access to approved branches and environments.
  terraform_ci_subjects = {
    plan = [
      var.github_oidc_subject,
      "${local.github_repository_subject}:environment:terraform-plan"
    ]

    deploy = [
      "${local.github_repository_subject}:environment:terraform-deploy"
    ]

    destroy = [
      "${local.github_repository_subject}:environment:terraform-destroy"
    ]
  }

  # Restrict CI access to application state and its lock.
  ci_state_bucket_arn = "arn:aws:s3:::canopyops-ecsv1-tfstate-${var.aws_account_id}"
  ci_state_key        = "application/terraform.tfstate"
  ci_state_object_arn = "${local.ci_state_bucket_arn}/${local.ci_state_key}"
  ci_lock_object_arn  = "${local.ci_state_object_arn}.tflock"

  # Restrict private plans to this GitHub repository.
  ci_repository_id = "1487213499"
  ci_plan_arn      = "${local.ci_state_bucket_arn}/ci-plans/${local.ci_repository_id}/*"
}

# --------------------------------------------------
# 1. IAM roles and OIDC trust
# --------------------------------------------------

resource "aws_iam_role" "terraform_ci" {
  for_each = local.terraform_ci_subjects

  name                 = "canopyops-ecsv1-terraform-${each.key}"
  max_session_duration = 7200
  tags                 = var.tags

  # Only approved GitHub identities can assume these roles.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Effect = "Allow"

      Principal = {
        Federated = local.github_provider_arn
      }

      Action = "sts:AssumeRoleWithWebIdentity"

      Condition = {
        StringEquals = {
          "${local.github_issuer}:aud" = "sts.amazonaws.com"
          "${local.github_issuer}:sub" = each.value
        }
      }
    }]
  })
}

# --------------------------------------------------
# 2. S3 state access and locking
# --------------------------------------------------

resource "aws_iam_role_policy" "terraform_state" {
  for_each = aws_iam_role.terraform_ci

  name = "terraform-state-access"
  role = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        # Allow discovery of the application state.
        Sid      = "ListApplicationState"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = local.ci_state_bucket_arn

        Condition = {
          StringEquals = {
            "s3:prefix" = [
              local.ci_state_key,
              "${local.ci_state_key}.tflock",
              "env:/"
            ]
          }
        }
      },
      {
        # Plan reads state; deploy and destroy can update it.
        Sid    = "ApplicationStateAccess"
        Effect = "Allow"

        Action = each.key == "plan" ? [
          "s3:GetObject"
          ] : [
          "s3:GetObject",
          "s3:PutObject"
        ]

        Resource = local.ci_state_object_arn
      },
      {
        # Allow state locking without deleting the state itself.
        Sid    = "ApplicationStateLocking"
        Effect = "Allow"

        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]

        Resource = local.ci_lock_object_arn
      }
    ]
  })
}

# --------------------------------------------------
# 3. Private Terraform plan storage
# --------------------------------------------------

resource "aws_iam_role_policy" "terraform_private_plans" {
  for_each = aws_iam_role.terraform_ci

  name = "terraform-private-plan-access"
  role = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Sid    = "PrivatePlanAccess"
      Effect = "Allow"

      # Only the planning role can upload saved plans.
      Action = each.key == "plan" ? [
        "s3:GetObject",
        "s3:PutObject"
        ] : [
        "s3:GetObject"
      ]

      Resource = local.ci_plan_arn
    }]
  })
}

# --------------------------------------------------
# 4. Customer-managed KMS permissions
# --------------------------------------------------

resource "aws_iam_role_policy" "terraform_kms" {
  for_each = aws_iam_role.terraform_ci

  name = "terraform-state-kms-access"
  role = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Sid    = "UseStateEncryptionKey"
      Effect = "Allow"

      Action = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:GenerateDataKey"
      ]

      # Allow access to one approved encryption key.
      Resource = var.state_kms_key_arn

      Condition = {
        StringEquals = {
          "kms:ViaService"    = "s3.${var.aws_region}.amazonaws.com"
          "kms:CallerAccount" = var.aws_account_id
        }

        # Limit encryption to application state, locks and plans.
        StringLike = {
          "kms:EncryptionContext:aws:s3:arn" = [
            local.ci_state_object_arn,
            local.ci_lock_object_arn,
            local.ci_plan_arn
          ]
        }
      }
    }]
  })
}

# --------------------------------------------------
# 5. Infrastructure read permissions
# --------------------------------------------------

resource "aws_iam_role_policy" "terraform_infrastructure_read" {
  for_each = aws_iam_role.terraform_ci

  name = "terraform-infrastructure-read"
  role = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        # EC2 discovery requires wildcard resource scope.
        Sid    = "ReadNetworkConfiguration"
        Effect = "Allow"

        Action = [
          "ec2:DescribeVpcs",
          "ec2:DescribeNetworkAcls",
          "ec2:DescribeVpcAttribute",
          "ec2:DescribeSubnets",
          "ec2:DescribeRouteTables",
          "ec2:DescribeInternetGateways",
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeSecurityGroupRules",
          "ec2:DescribeAvailabilityZones",
          "ec2:DescribeNetworkInterfaces",
          "ec2:DescribeTags",
          "ec2:DescribeAccountAttributes"
        ]

        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      },
      {
        # Inspect the application ECS cluster and service.
        Sid    = "ReadECSResources"
        Effect = "Allow"

        Action = [
          "ecs:DescribeClusters",
          "ecs:DescribeServices",
          "ecs:ListTagsForResource"
        ]

        Resource = [
          "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:cluster/canopyops-ecsv1",
          "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:service/canopyops-ecsv1/*",
          "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}:task-definition/canopyops-ecsv1-*:*"
        ]
      },
      {
        # Task-definition discovery does not support ARN scoping.
        Sid      = "ReadTaskDefinitions"
        Effect   = "Allow"
        Action   = ["ecs:DescribeTaskDefinition"]
        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      },
      {
        # Inspect RDS configuration without retrieving credentials.
        Sid    = "ReadDatabaseConfiguration"
        Effect = "Allow"

        Action = [
          "rds:DescribeDBInstances",
          "rds:DescribeDBSubnetGroups",
          "rds:DescribeDBParameterGroups",
          "rds:DescribeDBParameters",
          "rds:DescribeDBSnapshots",
          "rds:DescribeDBEngineVersions",
          "rds:ListTagsForResource"
        ]

        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      },
      {
        # Inspect load balancers, listeners and target groups.
        Sid    = "ReadLoadBalancerConfiguration"
        Effect = "Allow"

        Action = [
          "elasticloadbalancing:DescribeLoadBalancers",
          "elasticloadbalancing:DescribeLoadBalancerAttributes",
          "elasticloadbalancing:DescribeListeners",
          "elasticloadbalancing:DescribeListenerAttributes",
          "elasticloadbalancing:DescribeTargetGroups",
          "elasticloadbalancing:DescribeTargetGroupAttributes",
          "elasticloadbalancing:DescribeTargetHealth",
          "elasticloadbalancing:DescribeTags"
        ]

        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      },
      {
        # Read application logging configuration.
        Sid    = "DiscoverLogGroups"
        Effect = "Allow"

        Action   = ["logs:DescribeLogGroups"]
        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.aws_region
          }
        }
      },
      {
        Sid    = "ReadApplicationLogTags"
        Effect = "Allow"

        Action = [
          "logs:ListTagsForResource",
          "logs:ListTagsLogGroup"
        ]

        Resource = [
          "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/ecs/canopyops-ecsv1",
          "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/aws/rds/instance/canopyops-ecsv1-*"
        ]
      },
      {
        # Inspect application IAM roles without modifying them.
        Sid    = "ReadApplicationIAMRoles"
        Effect = "Allow"

        Action = [
          "iam:GetRole",
          "iam:GetRolePolicy",
          "iam:ListRolePolicies",
          "iam:ListAttachedRolePolicies",
          "iam:ListRoleTags",
          "iam:ListInstanceProfilesForRole"
        ]

        Resource = [
          "arn:aws:iam::${var.aws_account_id}:role/canopyops-ecsv1-task",
          "arn:aws:iam::${var.aws_account_id}:role/canopyops-ecsv1-*-execution"
        ]
      },
      {
        # Inspect runtime secret metadata, not password values.
        Sid    = "ReadApplicationSecretMetadata"
        Effect = "Allow"

        Action = [
          "secretsmanager:DescribeSecret",
          "secretsmanager:ListSecretVersionIds",
          "secretsmanager:GetResourcePolicy"
        ]

        Resource = "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:canopyops-ecsv1/*"
      },
      {
        # Inspect the retained ECR repository.
        Sid    = "ReadApplicationRegistry"
        Effect = "Allow"

        Action = [
          "ecr:DescribeRepositories",
          "ecr:DescribeImages",
          "ecr:ListTagsForResource"
        ]

        Resource = module.ecr.repository_arn
      },
      {
        # Discover hosted zones and DNS changes.
        Sid    = "ReadDNSConfiguration"
        Effect = "Allow"

        Action = [
          "route53:ListHostedZones",
          "route53:ListHostedZonesByName",
          "route53:GetHostedZone",
          "route53:ListResourceRecordSets",
          "route53:ListTagsForResource",
          "route53:GetChange"
        ]

        Resource = "*"
      },
      {
        # Discover regional ACM certificate configuration.
        Sid    = "ReadCertificateConfiguration"
        Effect = "Allow"

        Action = [
          "acm:ListCertificates",
          "acm:DescribeCertificate",
          "acm:ListTagsForCertificate"
        ]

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

# Restrict access to the ECSv1 application log bucket.
locals {
  ci_alb_logs_bucket_arn = "arn:aws:s3:::canopyops-ecsv1-alb-logs-${var.aws_account_id}"
}

resource "aws_iam_role_policy" "terraform_alb_logs_read" {
  for_each = aws_iam_role.terraform_ci

  name = "terraform-alb-logs-read"
  role = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Sid    = "ReadALBLogBucketConfiguration"
      Effect = "Allow"

      # Read bucket configuration without reading log contents.
      Action = [
        "s3:GetBucketLocation",
        "s3:GetBucketVersioning",
        "s3:GetBucketPolicy",
        "s3:GetBucketPolicyStatus",
        "s3:GetBucketPublicAccessBlock",
        "s3:GetBucketOwnershipControls",
        "s3:GetEncryptionConfiguration",
        "s3:GetLifecycleConfiguration",
        "s3:GetBucketTagging",
        "s3:GetBucketAcl",
        "s3:ListBucket",
        "s3:GetBucketCORS",
        "s3:GetBucketWebsite",
        "s3:GetAccelerateConfiguration",
        "s3:GetBucketRequestPayment",
        "s3:GetBucketLogging",
        "s3:GetBucketObjectLockConfiguration",
        "s3:GetReplicationConfiguration"
      ]

      Resource = local.ci_alb_logs_bucket_arn
    }]
  })
}
