variable "aws_region" {
  description = "AWS Region for Terraform state storage."
  type        = string
  default     = "eu-west-2"
}

variable "state_bucket_name" {
  description = "Globally unique name for the Terraform state bucket."
  type        = string
}

variable "tags" {
  description = "Tags applied to bootstrap resources."
  type        = map(string)

  default = {
    Project     = "canopyops-ecsv1"
    Environment = "demo"
    ManagedBy   = "Terraform"
  }
}

variable "state_keys" {
  description = "Exact state object keys that approved recovery roles can list and restore."
  type        = set(string)
  default = [
    "bootstrap/terraform.tfstate",
    "registry/terraform.tfstate",
    "application/terraform.tfstate"
  ]

  validation {
    condition = length(var.state_keys) > 0 && alltrue([
      for key in var.state_keys : endswith(key, ".tfstate") && !startswith(key, "/") && length(regexall("[?*]", key)) == 0
    ])
    error_message = "Provide exact relative .tfstate keys without wildcard characters."
  }
}

variable "state_recovery_role_arns" {
  description = "Explicit same-account IAM roles approved for state recovery. Empty grants no additional access."
  type        = set(string)
  default     = []

  validation {
    condition = alltrue([
      for arn in var.state_recovery_role_arns : can(regex("^arn:aws:iam::${var.aws_account_id}:role/[A-Za-z0-9_+=,.@/-]+$", arn))
    ])
    error_message = "Recovery principals must be explicit same-account IAM role ARNs, without wildcards."
  }
}

variable "aws_account_id" {
  description = "Expected account for bootstrap and KMS policies; not a credential."
  type        = string
  default     = "667819981432"
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a twelve-digit AWS account ID."
  }
}

variable "state_kms_admin_principal_arns" {
  description = "Existing same-account IAM users or roles that administer the retained key; include the identity applying bootstrap."
  type        = set(string)
  # Required to avoid switching state encryption without an explicitly authorized operator.
  validation {
    condition = length(var.state_kms_admin_principal_arns) > 0 && alltrue([
      for arn in var.state_kms_admin_principal_arns : can(regex("^arn:aws:iam::${var.aws_account_id}:(role|user)/[A-Za-z0-9_+=,.@/-]+$", arn)) && length(regexall("[?*]", arn)) == 0
    ])
    error_message = "Name at least one existing same-account IAM administrator user or role, without wildcards or STS session ARNs."
  }
}

variable "state_kms_role_arns" {
  description = "Existing same-account backend/CI roles permitted to use this key through S3; S3 policies still limit each role's object access."
  type        = set(string)
  default     = []
  validation {
    condition = alltrue([
      for arn in var.state_kms_role_arns : can(regex("^arn:aws:iam::${var.aws_account_id}:role/[A-Za-z0-9_+=,.@/-]+$", arn)) && length(regexall("[?*]", arn)) == 0
    ])
    error_message = "KMS users must be explicit same-account IAM role ARNs."
  }
}

variable "enforce_state_kms_writes" {
  description = "Enable only after all three backends, CI plan uploads and recovery clients explicitly use the new key."
  type        = bool
  default     = false
}