locals {
  github_issuer       = "token.actions.githubusercontent.com"
  github_provider_arn = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn
}

# One GitHub provider is shared per account. Reuse it unless creation is explicit.
data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1
  arn   = "arn:aws:iam::${var.aws_account_id}:oidc-provider/${local.github_issuer}"
}

resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_github_oidc_provider ? 1 : 0
  url            = "https://${local.github_issuer}"
  client_id_list = ["sts.amazonaws.com"]
  tags           = var.tags

  # Other workflows may share this provider; registry teardown must not remove it.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_role" "ecr_publish" {
  name                 = "canopyops-ecsv1-ecr-publish"
  max_session_duration = 3600
  tags                 = var.tags

  # Trust controls WHO can assume the role; permissions below control WHAT it can do.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = local.github_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          # Require a token intended for AWS and this repository's main branch only.
          "${local.github_issuer}:aud" = "sts.amazonaws.com"
          "${local.github_issuer}:sub" = var.github_oidc_subject
        }
      }
    }]
  })

  lifecycle {
    precondition {
      condition     = var.create_github_oidc_provider ? true : contains(data.aws_iam_openid_connect_provider.github[0].client_id_list, "sts.amazonaws.com")
      error_message = "The existing GitHub provider must include the sts.amazonaws.com audience; review its owner before changing it."
    }
  }
}

resource "aws_iam_role_policy" "ecr_publish" {
  name = "publish-application-image"
  role = aws_iam_role.ecr_publish.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # ECR login requires account-wide token access; repository ARNs are unsupported.
        Sid      = "RegistryLogin"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        # Upload and inspect images in this repository only; no delete or deploy access.
        Sid    = "PublishApplicationImage"
        Effect = "Allow"
        Action = [
          "ecr:DescribeImages",
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage"
        ]
        Resource = module.ecr.repository_arn
      }
    ]
  })
}