mock_provider "aws" {
  override_during = plan
}

variables {
  repository_name = "fictional-project/api"
}

run "secure_import_defaults" {
  command = plan

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE" && !aws_ecr_repository.this.force_delete && aws_ecr_repository.this.encryption_configuration[0].encryption_type == "AES256" && aws_ecr_repository.this.image_scanning_configuration[0].scan_on_push
    error_message = "Repository must retain immutable tags, encryption, scan-on-push and non-forced deletion."
  }

  assert {
    condition     = length(aws_ecr_lifecycle_policy.this) == 0
    error_message = "Import must not enable automatic image expiration by default."
  }
}

run "bounded_retention_is_explicit" {
  command = plan
  variables {
    enable_lifecycle_policy = true
    retained_image_count    = 30
    untagged_retention_days = 14
  }

  assert {
    condition     = length(aws_ecr_lifecycle_policy.this) == 1 && aws_ecr_lifecycle_policy.this[0].repository == var.repository_name
    error_message = "Optional retention must apply only to this repository."
  }

  assert {
    condition     = jsondecode(aws_ecr_lifecycle_policy.this[0].policy).rules[0].selection.tagStatus == "untagged" && jsondecode(aws_ecr_lifecycle_policy.this[0].policy).rules[0].selection.countNumber == 14 && jsondecode(aws_ecr_lifecycle_policy.this[0].policy).rules[1].selection.tagStatus == "any" && jsondecode(aws_ecr_lifecycle_policy.this[0].policy).rules[1].selection.countType == "imageCountMoreThan" && jsondecode(aws_ecr_lifecycle_policy.this[0].policy).rules[1].selection.countNumber == 30 && jsondecode(aws_ecr_lifecycle_policy.this[0].policy).rules[1].rulePriority > jsondecode(aws_ecr_lifecycle_policy.this[0].policy).rules[0].rulePriority
    error_message = "Retention must preserve the configured limits and leave the any-image rule last."
  }
}

run "invalid_repository_name_rejected" {
  command = plan
  variables {
    repository_name = "Invalid/Repository"
  }
  expect_failures = [var.repository_name]
}

run "unbounded_image_count_rejected" {
  command = plan
  variables {
    retained_image_count = 0
  }
  expect_failures = [var.retained_image_count]
}
