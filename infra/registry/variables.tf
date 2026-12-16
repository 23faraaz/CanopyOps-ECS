variable "aws_region" {
  description = "AWS Region containing the retained repository."
  type        = string
  default     = "eu-west-2"
}

variable "aws_account_id" {
  description = "Expected AWS account ID; this identifier is not a credential."
  type        = string
  default     = "667819981432"

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a twelve-digit AWS account ID."
  }
}

variable "repository_name" {
  description = "Existing repository to import into this registry state."
  type        = string
  default     = "canopyops-ecsv1/api"
}

variable "enable_lifecycle_policy" {
  description = "Enable automatic expiration only after preview and approval."
  type        = bool
  default     = false
}

variable "retained_image_count" {
  description = "Image count limit for the optional expiration policy."
  type        = number
  default     = 20
}

variable "untagged_retention_days" {
  description = "Untagged image age limit for the optional expiration policy."
  type        = number
  default     = 7
}

variable "tags" {
  description = "Common registry tags; tag changes must be reviewed after import."
  type        = map(string)
  default = {
    Project     = "canopyops-ecsv1"
    Environment = "demo"
    ManagedBy   = "Terraform"
  }
}

variable "create_github_oidc_provider" {
  description = "False reuses the account's GitHub provider; set true only after confirming none exists."
  type        = bool
  default     = false
}

variable "github_oidc_subject" {
  description = "Exact main-branch subject; defaults to the ID-bearing format used by new GitHub repositories."
  type        = string
  # Public GitHub metadata: owner 213287679, repository 1487213499.
  default = "repo:23faraaz@213287679/CanopyOps-ECS@1487213499:ref:refs/heads/main"

  validation {
    # Allow the legacy format only if this repository actually uses it; never a wildcard.
    condition = contains([
      "repo:23faraaz@213287679/CanopyOps-ECS@1487213499:ref:refs/heads/main",
      "repo:23faraaz/CanopyOps-ECS:ref:refs/heads/main"
    ], var.github_oidc_subject)
    error_message = "Trust must name only 23faraaz/CanopyOps-ECS on main, using its actual GitHub subject format."
  }
}

variable "state_kms_key_arn" {
  description = "ARN of the KMS key used to encrypt Terraform state."
  type        = string

  validation {
    condition = can(regex(
      "^arn:aws:kms:${var.aws_region}:${var.aws_account_id}:key/[a-f0-9-]{36}$",
      var.state_kms_key_arn
    ))
    error_message = "Provide a KMS key ARN from the expected account and region."
  }
}