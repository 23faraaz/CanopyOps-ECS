locals {
  ci_edge_prefix = "arn:aws:elasticloadbalancing:${var.aws_region}:${var.aws_account_id}"

  ci_alb_resources = [
    "${local.ci_edge_prefix}:loadbalancer/app/canopyops-ecsv1-alb/*",
    "${local.ci_edge_prefix}:listener/app/canopyops-ecsv1-alb/*/*"
  ]

  ci_target_groups = "${local.ci_edge_prefix}:targetgroup/api-*/*"

  ci_certificate_resources = "arn:aws:acm:${var.aws_region}:${var.aws_account_id}:certificate/*"

  ci_hosted_zone_arn = "arn:aws:route53:::hostedzone/Z04944632GJ89SE2C3524"

  ci_application_domain = "tm.canopyops.faraazmo.co.uk"

  ci_application_log_groups = [
    "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/ecs/canopyops-ecsv1",
    "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/ecs/canopyops-ecsv1:*",
    "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/aws/rds/instance/canopyops-ecsv1-postgres/*"
  ]
}

# --------------------------------------------------
# 1. ALB and S3 deployment
# --------------------------------------------------

resource "aws_iam_policy" "terraform_deploy_edge" {
  name        = "canopyops-ecsv1-terraform-deploy-edge"
  description = "Application load balancing and access-log configuration."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "CreateApplicationLoadBalancer"
        Effect = "Allow"

        Action = [
          "elasticloadbalancing:CreateLoadBalancer",
          "elasticloadbalancing:CreateListener",
          "elasticloadbalancing:AddTags"
        ]

        Resource = local.ci_alb_resources
      },
      {
        Sid    = "ConfigureApplicationLoadBalancer"
        Effect = "Allow"

        Action = [
          "elasticloadbalancing:ModifyLoadBalancerAttributes",
          "elasticloadbalancing:ModifyListener",
          "elasticloadbalancing:ModifyListenerAttributes",
          "elasticloadbalancing:SetSecurityGroups",
          "elasticloadbalancing:SetSubnets",
          "elasticloadbalancing:AddListenerCertificates",
          "elasticloadbalancing:RemoveListenerCertificates",
          "elasticloadbalancing:AddTags",
          "elasticloadbalancing:RemoveTags"
        ]

        Resource = local.ci_alb_resources
      },
      {
        Sid      = "CreateTaggedTargetGroup"
        Effect   = "Allow"
        Action   = ["elasticloadbalancing:CreateTargetGroup"]
        Resource = local.ci_target_groups

        Condition = {
          StringEquals = {
            "aws:RequestTag/Project" = "canopyops-ecsv1"
          }
        }
      },
      {
        Sid      = "TagNewTargetGroup"
        Effect   = "Allow"
        Action   = ["elasticloadbalancing:AddTags"]
        Resource = local.ci_target_groups

        Condition = {
          StringEquals = {
            "aws:RequestTag/Project"            = "canopyops-ecsv1"
            "elasticloadbalancing:CreateAction" = "CreateTargetGroup"
          }
        }
      },
      {
        Sid    = "ManageProjectTargetGroups"
        Effect = "Allow"

        Action = [
          "elasticloadbalancing:ModifyTargetGroup",
          "elasticloadbalancing:ModifyTargetGroupAttributes",
          "elasticloadbalancing:DeleteTargetGroup",
          "elasticloadbalancing:AddTags",
          "elasticloadbalancing:RemoveTags"
        ]

        Resource = local.ci_target_groups

        Condition = {
          StringEquals = {
            "aws:ResourceTag/Project" = "canopyops-ecsv1"
          }
        }
      },
      {
        Sid    = "ManageApplicationLogBucket"
        Effect = "Allow"

        Action = [
          "s3:CreateBucket",
          "s3:PutBucketTagging",
          "s3:PutBucketPolicy",
          "s3:PutBucketPublicAccessBlock",
          "s3:PutBucketOwnershipControls",
          "s3:PutEncryptionConfiguration",
          "s3:PutBucketVersioning",
          "s3:PutLifecycleConfiguration"
        ]

        Resource = local.ci_alb_logs_bucket_arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_deploy_edge" {
  role       = aws_iam_role.terraform_ci["deploy"].name
  policy_arn = aws_iam_policy.terraform_deploy_edge.arn
}

# --------------------------------------------------
# 2. ALB and S3 destruction
# --------------------------------------------------

resource "aws_iam_policy" "terraform_destroy_edge" {
  name        = "canopyops-ecsv1-terraform-destroy-edge"
  description = "Application load balancer and access-log teardown."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "PrepareAndDeleteApplicationALB"
        Effect = "Allow"

        Action = [
          "elasticloadbalancing:ModifyLoadBalancerAttributes",
          "elasticloadbalancing:DeleteListener",
          "elasticloadbalancing:DeleteLoadBalancer"
        ]

        Resource = local.ci_alb_resources
      },
      {
        Sid      = "DeleteProjectTargetGroups"
        Effect   = "Allow"
        Action   = ["elasticloadbalancing:DeleteTargetGroup"]
        Resource = local.ci_target_groups

        Condition = {
          StringEquals = {
            "aws:ResourceTag/Project" = "canopyops-ecsv1"
          }
        }
      },
      {
        Sid    = "RemoveLogBucketConfiguration"
        Effect = "Allow"

        Action = [
          "s3:DeleteBucket",
          "s3:DeleteBucketPolicy",
          "s3:PutBucketPublicAccessBlock",
          "s3:PutBucketOwnershipControls",
          "s3:PutEncryptionConfiguration",
          "s3:PutLifecycleConfiguration",
          "s3:PutBucketVersioning",
          "s3:ListBucket",
          "s3:ListBucketVersions",
          "s3:ListBucketMultipartUploads"
        ]

        Resource = local.ci_alb_logs_bucket_arn
      },
      {
        Sid    = "DeleteApplicationAccessLogs"
        Effect = "Allow"

        Action = [
          "s3:DeleteObject",
          "s3:DeleteObjectVersion",
          "s3:AbortMultipartUpload"
        ]

        Resource = "${local.ci_alb_logs_bucket_arn}/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_destroy_edge" {
  role       = aws_iam_role.terraform_ci["destroy"].name
  policy_arn = aws_iam_policy.terraform_destroy_edge.arn
}

# --------------------------------------------------
# 3. ACM, DNS and CloudWatch deployment
# --------------------------------------------------

resource "aws_iam_policy" "terraform_deploy_dns_logging" {
  name        = "canopyops-ecsv1-terraform-deploy-dns-logging"
  description = "Application certificates, DNS records and log groups."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "RequestApplicationCertificate"
        Effect   = "Allow"
        Action   = ["acm:RequestCertificate"]
        Resource = "*"

        Condition = {
          StringEquals = {
            "aws:RequestedRegion"    = var.aws_region
            "aws:RequestTag/Project" = "canopyops-ecsv1"
          }

          "ForAllValues:StringEquals" = {
            "acm:DomainNames" = [
              local.ci_application_domain
            ]
          }

          Null = {
            "acm:DomainNames" = "false"
          }
        }
      },
      {
        Sid      = "TagApplicationCertificate"
        Effect   = "Allow"
        Action   = ["acm:AddTagsToCertificate"]
        Resource = local.ci_certificate_resources

        Condition = {
          StringEquals = {
            "aws:RequestTag/Project" = "canopyops-ecsv1"
            "aws:RequestedRegion"    = var.aws_region
          }
        }
      },
      {
        Sid    = "ManageProjectCertificate"
        Effect = "Allow"

        Action = [
          "acm:DeleteCertificate",
          "acm:UpdateCertificateOptions",
          "acm:AddTagsToCertificate",
          "acm:RemoveTagsFromCertificate"
        ]

        Resource = local.ci_certificate_resources

        Condition = {
          StringEquals = {
            "aws:ResourceTag/Project" = "canopyops-ecsv1"
          }
        }
      },
      {
        Sid      = "ManageApplicationDNS"
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = local.ci_hosted_zone_arn

        Condition = {
          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = [
              local.ci_application_domain
            ]

            "route53:ChangeResourceRecordSetsRecordTypes" = ["A"]

            "route53:ChangeResourceRecordSetsActions" = [
              "CREATE", "UPSERT", "DELETE"
            ]
          }
        }
      },
      {
        Sid      = "ManageCertificateValidationRecords"
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = local.ci_hosted_zone_arn

        Condition = {
          "ForAllValues:StringLike" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = [
              "_*.${local.ci_application_domain}"
            ]
          }

          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsRecordTypes" = ["CNAME"]

            "route53:ChangeResourceRecordSetsActions" = [
              "CREATE", "UPSERT", "DELETE"
            ]
          }
        }
      },
      {
        Sid    = "ManageApplicationLogGroups"
        Effect = "Allow"

        Action = [
          "logs:CreateLogGroup",
          "logs:PutRetentionPolicy",
          "logs:DeleteRetentionPolicy",
          "logs:TagResource",
          "logs:UntagResource",
          "logs:TagLogGroup",
          "logs:UntagLogGroup"
        ]

        Resource = local.ci_application_log_groups
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_deploy_dns_logging" {
  role       = aws_iam_role.terraform_ci["deploy"].name
  policy_arn = aws_iam_policy.terraform_deploy_dns_logging.arn
}

# --------------------------------------------------
# 4. ACM, DNS and CloudWatch destruction
# --------------------------------------------------

resource "aws_iam_policy" "terraform_destroy_dns_logging" {
  name        = "canopyops-ecsv1-terraform-destroy-dns-logging"
  description = "Application certificate, DNS and log group teardown."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "DeleteApplicationCertificates"
        Effect   = "Allow"
        Action   = ["acm:DeleteCertificate"]
        Resource = local.ci_certificate_resources

        Condition = {
          StringEquals = {
            "aws:ResourceTag/Project" = "canopyops-ecsv1"
          }
        }
      },
      {
        Sid      = "DeleteApplicationDNS"
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = local.ci_hosted_zone_arn

        Condition = {
          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = [
              local.ci_application_domain
            ]

            "route53:ChangeResourceRecordSetsRecordTypes" = ["A"]
            "route53:ChangeResourceRecordSetsActions"     = ["DELETE"]
          }
        }
      },
      {
        Sid      = "DeleteCertificateValidationRecords"
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = local.ci_hosted_zone_arn

        Condition = {
          "ForAllValues:StringLike" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = [
              "_*.${local.ci_application_domain}"
            ]
          }

          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsRecordTypes" = ["CNAME"]
            "route53:ChangeResourceRecordSetsActions"     = ["DELETE"]
          }
        }
      },
      {
        Sid      = "DeleteApplicationLogGroups"
        Effect   = "Allow"
        Action   = ["logs:DeleteLogGroup"]
        Resource = local.ci_application_log_groups
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_destroy_dns_logging" {
  role       = aws_iam_role.terraform_ci["destroy"].name
  policy_arn = aws_iam_policy.terraform_destroy_dns_logging.arn
}
