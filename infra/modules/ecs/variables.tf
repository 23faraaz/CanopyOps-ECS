variable "name" {
  description = "Shared application name prefix."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,39}$", var.name))
    error_message = "Use a lowercase name of 3 to 40 letters, numbers and hyphens, starting with a letter."
  }
}

variable "aws_region" {
  description = "Region of the provider, ECR repository, secrets and log group."
  type        = string
}

variable "aws_account_id" {
  description = "Expected account for scoped IAM trust and resource permissions; not a credential."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a twelve-digit account ID."
  }
}

variable "repository" {
  description = "Existing ECR metadata read by the root, without access to another Terraform state's contents."
  type = object({
    arn = string
    url = string
  })

  validation {
    condition     = can(regex("^${var.aws_account_id}[.]dkr[.]ecr[.]${var.aws_region}[.]amazonaws[.]com/[a-z0-9][a-z0-9._/-]+$", var.repository.url)) && var.repository.arn == "arn:aws:ecr:${var.aws_region}:${var.aws_account_id}:repository/${trimprefix(var.repository.url, "${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/")}"
    error_message = "Repository ARN and URL must identify the same repository in the configured account/region."
  }
}

variable "image_digest" {
  description = "Exact runnable Linux/amd64 image digest, verified by the owner before release."
  type        = string

  validation {
    condition     = can(regex("^sha256:[0-9a-f]{64}$", var.image_digest))
    error_message = "Use a full sha256 image digest, not a tag, Git commit or mutable latest reference."
  }
}

variable "database" {
  description = "Private connection metadata and secret-container identifiers only; never secret values."
  type = object({
    address           = string
    port              = number
    database_name     = string
    master_secret_arn = string
    runtime_secret_arns = object({
      reader = string
      writer = string
    })
  })

  validation {
    condition     = var.database.port == 5432 && var.database.database_name == "canopy"
    error_message = "This application expects PostgreSQL database canopy on port 5432."
  }

  validation {
    condition = alltrue([
      for arn in [var.database.master_secret_arn, var.database.runtime_secret_arns.reader, var.database.runtime_secret_arns.writer] : can(regex("^arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:[A-Za-z0-9/_+=.@!-]+$", arn))
    ]) && length(toset([var.database.master_secret_arn, var.database.runtime_secret_arns.reader, var.database.runtime_secret_arns.writer])) == 3
    error_message = "Use three distinct secret ARNs from the configured account/region."
  }
}

variable "subnet_ids" {
  description = "Named public subnets for explicit public-IP Fargate networking without NAT."
  type        = map(string)

  validation {
    condition = length(toset(values(var.subnet_ids))) >= 2 && alltrue([
      for id in values(var.subnet_ids) : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))
    ])
    error_message = "Provide at least two distinct valid public subnet IDs."
  }
}

variable "security_group_id" {
  description = "Application group: inbound API traffic only from the ALB, outbound PostgreSQL and HTTPS."
  type        = string

  validation {
    condition     = can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", var.security_group_id))
    error_message = "Provide the application security-group ID."
  }
}

variable "target_group_arn" {
  description = "IP target group ARN exposed by the ALB module after HTTPS-listener association."
  type        = string

  validation {
    condition     = startswith(var.target_group_arn, "arn:aws:elasticloadbalancing:${var.aws_region}:${var.aws_account_id}:targetgroup/")
    error_message = "Use the application's regional target group from this account."
  }
}

variable "enable_bootstrap_task" {
  description = "Provision the one-off administrator bootstrap definition/role; remove after initialization. No task starts automatically."
  type        = bool
  default     = false

  validation {
    condition     = !var.enable_bootstrap_task || (var.name == "canopyops-ecsv1" && var.aws_region == "eu-west-2")
    error_message = "The current guarded bootstrap application supports only canopyops-ecsv1 in London."
  }
}

variable "api_desired_count" {
  description = "API replica count; zero until initialization and runtime secrets are verified."
  type        = number
  default     = 0

  validation {
    condition     = var.api_desired_count == floor(var.api_desired_count) && var.api_desired_count >= 0 && var.api_desired_count <= 2
    error_message = "Use zero, one or two API tasks for this bounded rehearsal."
  }

  validation {
    condition     = var.api_desired_count == 0 || (var.database_initialized && var.runtime_secrets_ready && !var.enable_bootstrap_task)
    error_message = "Keep API tasks at zero until SQL initialization/secrets are verified and bootstrap access is removed."
  }
}

variable "database_initialized" {
  description = "Owner attestation that schema, restricted roles and SQL permissions were verified; not an automatic test."
  type        = bool
  default     = false
}

variable "runtime_secrets_ready" {
  description = "Owner attestation that reader/writer secret values match the restricted SQL roles."
  type        = bool
  default     = false
}

variable "generator_cycles" {
  description = "Bounded writer cycles; continuous simulation is intentionally unavailable in this task definition."
  type        = number
  default     = 12

  validation {
    condition     = var.generator_cycles == floor(var.generator_cycles) && var.generator_cycles >= 1 && var.generator_cycles <= 360
    error_message = "Use a whole number of cycles from 1 to 360; zero/continuous is not allowed."
  }

  validation {
    condition     = var.generator_cycles * var.generator_interval_seconds <= 1800
    error_message = "The configured writer run must fit within thirty minutes."
  }
}

variable "generator_interval_seconds" {
  description = "Delay between synthetic cycles, in seconds."
  type        = number
  default     = 5

  validation {
    condition     = var.generator_interval_seconds == floor(var.generator_interval_seconds) && var.generator_interval_seconds >= 1 && var.generator_interval_seconds <= 60
    error_message = "Use a whole number of seconds from 1 to 60."
  }
}

variable "tags" {
  description = "Common resource tags supplied by the application root."
  type        = map(string)
  default     = {}
}
