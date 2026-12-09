variable "name" {
  description = "Name prefix shared with the application VPC."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,39}$", var.name))
    error_message = "Use a lowercase name of 3 to 40 letters, numbers and hyphens, starting with a letter."
  }
}

variable "vpc_id" {
  description = "VPC ID supplied by the VPC module; all application groups belong to this VPC."
  type        = string

  validation {
    condition     = can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", var.vpc_id))
    error_message = "Provide a valid AWS VPC ID."
  }
}

variable "tags" {
  description = "Common tags supplied by the application root."
  type        = map(string)
  default     = {}
}
