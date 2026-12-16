module "ecr" {
  source = "../modules/ecr"

  repository_name         = var.repository_name
  enable_lifecycle_policy = var.enable_lifecycle_policy
  retained_image_count    = var.retained_image_count
  untagged_retention_days = var.untagged_retention_days
  tags                    = var.tags
}
