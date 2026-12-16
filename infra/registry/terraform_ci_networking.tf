locals {
  ci_network_prefix = "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}"

  ci_network_resources = [
    for type in [
      "vpc",
      "subnet",
      "internet-gateway",
      "route-table",
      "security-group",
      "security-group-rule"
    ] : "${local.ci_network_prefix}:${type}/*"
  ]

  ci_network_tag_condition = {
    StringEquals = {
      "aws:ResourceTag/Project" = "canopyops-ecsv1"
      "aws:RequestedRegion"     = var.aws_region
    }
  }
}

# Networking permissions for application deployment.
resource "aws_iam_policy" "terraform_deploy_network" {
  name        = "canopyops-ecsv1-terraform-deploy-network"
  description = "Scoped networking permissions for CanopyOps deployment."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "CreateTaggedNetworkResources"
        Effect = "Allow"

        Action = [
          "ec2:CreateVpc",
          "ec2:CreateInternetGateway",
          "ec2:CreateSubnet",
          "ec2:CreateRouteTable",
          "ec2:CreateSecurityGroup"
        ]

        Resource = local.ci_network_resources

        Condition = {
          StringEquals = {
            "aws:RequestTag/Project" = "canopyops-ecsv1"
            "aws:RequestedRegion"    = var.aws_region
          }
        }
      },
      {
        Sid    = "ConfigureProjectNetwork"
        Effect = "Allow"

        Action = [
          "ec2:CreateSubnet",
          "ec2:CreateRouteTable",
          "ec2:CreateSecurityGroup",
          "ec2:ModifyVpcAttribute",
          "ec2:ModifySubnetAttribute",
          "ec2:AttachInternetGateway",
          "ec2:AssociateRouteTable",
          "ec2:ReplaceRouteTableAssociation",
          "ec2:DisassociateRouteTable",
          "ec2:CreateRoute",
          "ec2:ReplaceRoute",
          "ec2:DeleteRoute",
          "ec2:AuthorizeSecurityGroupIngress",
          "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress",
          "ec2:RevokeSecurityGroupEgress",
          "ec2:ModifySecurityGroupRules"
        ]

        Resource  = local.ci_network_resources
        Condition = local.ci_network_tag_condition
      },
      {
        Sid    = "TagNewNetworkResources"
        Effect = "Allow"

        Action   = ["ec2:CreateTags"]
        Resource = local.ci_network_resources

        Condition = {
          StringEquals = {
            "aws:RequestTag/Project" = "canopyops-ecsv1"
            "aws:RequestedRegion"    = var.aws_region

            "ec2:CreateAction" = [
              "CreateVpc",
              "CreateSubnet",
              "CreateRouteTable",
              "CreateInternetGateway",
              "CreateSecurityGroup",
              "AuthorizeSecurityGroupIngress",
              "AuthorizeSecurityGroupEgress"
            ]
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_deploy_network" {
  role       = aws_iam_role.terraform_ci["deploy"].name
  policy_arn = aws_iam_policy.terraform_deploy_network.arn
}

# Networking permissions for application destruction.
resource "aws_iam_policy" "terraform_destroy_network" {
  name        = "canopyops-ecsv1-terraform-destroy-network"
  description = "Scoped networking teardown permissions."
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Sid    = "DeleteProjectNetwork"
      Effect = "Allow"

      Action = [
        "ec2:DeleteVpc",
        "ec2:DeleteSubnet",
        "ec2:DetachInternetGateway",
        "ec2:DeleteInternetGateway",
        "ec2:DeleteRoute",
        "ec2:DisassociateRouteTable",
        "ec2:DeleteRouteTable",
        "ec2:RevokeSecurityGroupIngress",
        "ec2:RevokeSecurityGroupEgress",
        "ec2:DeleteSecurityGroup"
      ]

      Resource  = local.ci_network_resources
      Condition = local.ci_network_tag_condition
    }]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_destroy_network" {
  role       = aws_iam_role.terraform_ci["destroy"].name
  policy_arn = aws_iam_policy.terraform_destroy_network.arn
}
