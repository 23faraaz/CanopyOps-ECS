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
  description = "Explicit IAM roles approved for state recovery. Empty grants no additional access."
  type        = set(string)
  default     = []

  validation {
    condition = alltrue([
      for arn in var.state_recovery_role_arns : can(regex("^arn:aws:iam::[0-9]{12}:role/[A-Za-z0-9_+=,.@/-]+$", arn))
    ])
    error_message = "Recovery principals must be explicit IAM role ARNs, without wildcards."
  }
}
