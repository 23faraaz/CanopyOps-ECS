mock_provider "aws" {
  override_during = plan
  mock_data "aws_iam_openid_connect_provider" {
    defaults = { client_id_list = ["sts.amazonaws.com"] }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_ecr_repository" {
    defaults = { arn = "arn:aws:ecr:eu-west-2:123456789012:repository/canopyops-ecsv1/api" }
  }
}

variables {
  aws_account_id    = "123456789012"
  state_kms_key_arn = "arn:aws:kms:eu-west-2:123456789012:key/12345678-1234-1234-1234-123456789012"
}

run "reuse_provider_and_restrict_trust" {
  command = plan
  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0 && length(data.aws_iam_openid_connect_provider.github) == 1
    error_message = "Reuse mode must not create or modify the shared provider."
  }
  assert {
    condition     = jsondecode(aws_iam_role.ecr_publish.assume_role_policy).Statement[0].Principal.Federated == "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" && jsondecode(aws_iam_role.ecr_publish.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com" && jsondecode(aws_iam_role.ecr_publish.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:23faraaz@213287679/CanopyOps-ECS@1487213499:ref:refs/heads/main"
    error_message = "Only this repository's main-branch token intended for STS may assume the role."
  }
  assert {
    condition     = length(jsondecode(aws_iam_role_policy.ecr_publish.policy).Statement) == 2 && jsondecode(aws_iam_role_policy.ecr_publish.policy).Statement[0].Action == ["ecr:GetAuthorizationToken"] && jsondecode(aws_iam_role_policy.ecr_publish.policy).Statement[0].Resource == "*" && jsondecode(aws_iam_role_policy.ecr_publish.policy).Statement[1].Resource == module.ecr.repository_arn && toset(jsondecode(aws_iam_role_policy.ecr_publish.policy).Statement[1].Action) == toset(["ecr:DescribeImages", "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage"])
    error_message = "Publishing must grant only registry authentication and the exact repository upload/lookup actions."
  }
}

run "create_provider_only_when_requested" {
  command = plan
  variables { create_github_oidc_provider = true }
  assert {
    condition     = length(data.aws_iam_openid_connect_provider.github) == 0 && length(aws_iam_openid_connect_provider.github) == 1 && aws_iam_openid_connect_provider.github[0].url == "https://token.actions.githubusercontent.com" && aws_iam_openid_connect_provider.github[0].client_id_list == toset(["sts.amazonaws.com"])
    error_message = "Explicit creation must configure GitHub with the STS audience."
  }
}

run "legacy_subject_when_explicit" {
  command = plan
  variables { github_oidc_subject = "repo:23faraaz/CanopyOps-ECS:ref:refs/heads/main" }
  assert {
    condition     = jsondecode(aws_iam_role.ecr_publish.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == var.github_oidc_subject
    error_message = "An explicitly selected legacy subject must still match main exactly."
  }
}

run "wildcard_subject_rejected" {
  command = plan
  variables { github_oidc_subject = "repo:23faraaz/CanopyOps-ECS:*" }
  expect_failures = [var.github_oidc_subject]
}
