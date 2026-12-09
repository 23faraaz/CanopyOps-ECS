variable "repository_name" {
  description = "Name of the private ECR repository; import it first if it already exists."
  type        = string

  validation {
    condition     = length(var.repository_name) >= 2 && length(var.repository_name) <= 256 && can(regex("^[a-z][a-z0-9._/-]*[a-z0-9]$", var.repository_name)) && length(regexall("//", var.repository_name)) == 0
    error_message = "Use a lowercase ECR repository name of 2 to 256 characters without empty path segments."
  }
}

variable "enable_lifecycle_policy" {
  description = "Enable automatic image expiration only after reviewing an ECR lifecycle-policy preview."
  type        = bool
  default     = false
}

variable "retained_image_count" {
  description = "Maximum image count targeted by the optional lifecycle policy; ECR counts manifests, not Git commits."
  type        = number
  default     = 20

  validation {
    condition     = var.retained_image_count == floor(var.retained_image_count) && var.retained_image_count >= 10 && var.retained_image_count <= 1000
    error_message = "Retain a whole number between 10 and 1000 images."
  }
}

variable "untagged_retention_days" {
  description = "Age after which untagged images become eligible for optional expiration."
  type        = number
  default     = 7

  validation {
    condition     = var.untagged_retention_days == floor(var.untagged_retention_days) && var.untagged_retention_days >= 1 && var.untagged_retention_days <= 365
    error_message = "Untagged retention must be a whole number between 1 and 365 days."
  }
}

variable "tags" {
  description = "Common tags supplied by the registry root."
  type        = map(string)
  default     = {}
}
