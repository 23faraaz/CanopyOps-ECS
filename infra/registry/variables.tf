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
