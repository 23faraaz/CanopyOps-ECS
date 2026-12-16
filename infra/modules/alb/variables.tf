variable "name" {
  description = "Shared resource name prefix; the ALB name appends -alb."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,25}$", var.name)) && !endswith(var.name, "-") && !startswith(var.name, "internal-")
    error_message = "Use 3 to 26 lowercase letters, numbers or hyphens, starting with a letter; avoid a trailing hyphen or internal- prefix."
  }
}

variable "vpc_id" {
  description = "Application VPC ID for the IP target group."
  type        = string

  validation {
    condition     = can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", var.vpc_id))
    error_message = "Provide a valid application VPC ID."
  }
}

variable "subnet_ids" {
  description = "Named public subnet IDs; the caller must supply at least two AZs with internet-gateway routing."
  type        = map(string)

  validation {
    condition = length(toset(values(var.subnet_ids))) >= 2 && alltrue([
      for id in values(var.subnet_ids) : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))
    ])
    error_message = "Provide at least two distinct valid public subnet IDs."
  }
}

variable "security_group_id" {
  description = "ALB group ID allowing public 80/443 and egress to the application group on 8000."
  type        = string

  validation {
    condition     = can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", var.security_group_id))
    error_message = "Provide the ALB security-group ID."
  }
}

variable "aws_region" {
  description = "Regional provider location; the listener certificate must use this same region."
  type        = string
}

variable "certificate_arn" {
  description = "Validated regional ACM certificate ARN supplied by the ACM module."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:acm:[a-z0-9-]+:[0-9]{12}:certificate/[a-f0-9-]+$", var.certificate_arn)) && try(split(":", var.certificate_arn)[3] == var.aws_region, false)
    error_message = "Provide an ACM certificate ARN from the ALB's AWS region."
  }
}

variable "domain_name" {
  description = "Canonical HTTPS hostname and application A alias."
  type        = string

  validation {
    condition     = length(var.domain_name) <= 253 && can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?([.][a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$", var.domain_name))
    error_message = "Provide a lowercase DNS hostname without wildcard, scheme, path or trailing dot."
  }
}

variable "hosted_zone" {
  description = "Observed zone metadata supplied by the root's shared hosted-zone lookup."
  type = object({
    id           = string
    name         = string
    private_zone = bool
  })

  validation {
    condition     = can(regex("^Z[A-Z0-9]{4,31}$", var.hosted_zone.id)) && !var.hosted_zone.private_zone
    error_message = "Application DNS must use a valid public Route 53 zone."
  }

  validation {
    condition     = var.domain_name == trimsuffix(var.hosted_zone.name, ".") || endswith(var.domain_name, ".${trimsuffix(var.hosted_zone.name, ".")}")
    error_message = "The application hostname must belong to the selected hosted zone."
  }
}

variable "deletion_protection" {
  description = "Keep enabled during use; disable in a separately reviewed apply before intentional teardown."
  type        = bool
  default     = true
}

variable "access_log_bucket" {
  description = "Optional approved same-region S3 access-log bucket; null creates a private managed bucket. An external bucket owner must configure its policy/encryption/retention."
  type        = string
  default     = null

  validation {
    condition     = var.access_log_bucket == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.access_log_bucket))
    error_message = "Provide a bucket name, not an ARN or s3:// URL."
  }
}

variable "tags" {
  description = "Common resource tags supplied by the application root."
  type        = map(string)
  default     = {}
}

variable "aws_account_id" {
  description = "Account owning the ALB; scopes log delivery and the managed bucket name."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a twelve-digit AWS account ID."
  }
}
variable "log_force_destroy" {
  description = "Explicit teardown consent to remove bucket contents, including log versions."
  type        = bool
  default     = false
}