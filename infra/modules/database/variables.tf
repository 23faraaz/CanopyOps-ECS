variable "name" {
  description = "Shared resource name prefix; the database identifier appends -postgres."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,39}$", var.name)) && !endswith(var.name, "-") && length(regexall("--", var.name)) == 0
    error_message = "Use 3 to 40 lowercase letters, numbers and hyphens; start with a letter and avoid consecutive or trailing hyphens."
  }
}

variable "subnet_ids" {
  description = "Named isolated database subnet IDs from the VPC module; use at least two AZs."
  type        = map(string)

  validation {
    condition = length(toset(values(var.subnet_ids))) >= 2 && alltrue([
      for id in values(var.subnet_ids) : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))
    ])
    error_message = "Provide at least two distinct valid subnet IDs; the caller must ensure private routing and two AZs."
  }
}

variable "security_group_id" {
  description = "PostgreSQL security-group ID, accepting port 5432 only from application tasks."
  type        = string

  validation {
    condition     = can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", var.security_group_id))
    error_message = "Provide the PostgreSQL security-group ID."
  }
}

variable "engine_version" {
  description = "PostgreSQL 17 minor version; check London RDS availability before deploying."
  type        = string
  default     = "17.12"

  validation {
    condition     = can(regex("^17[.][0-9]+$", var.engine_version))
    error_message = "This module supports PostgreSQL 17 minor versions only; major upgrades require a separate review."
  }
}

variable "instance_class" {
  description = "Burstable Graviton instance class for the bounded rehearsal."
  type        = string
  default     = "db.t4g.micro"

  validation {
    condition     = contains(["db.t4g.micro", "db.t4g.small"], var.instance_class)
    error_message = "Choose db.t4g.micro or db.t4g.small; larger sizing requires a separate cost review."
  }
}

variable "allocated_storage" {
  description = "Allocated gp3 storage in GiB; storage autoscaling remains disabled."
  type        = number
  default     = 20

  validation {
    condition     = var.allocated_storage == floor(var.allocated_storage) && var.allocated_storage >= 20 && var.allocated_storage <= 100
    error_message = "Choose a whole number from 20 to 100 GiB; review the cost before increasing storage."
  }
}

variable "multi_az" {
  description = "Opt into a paid standby; false preserves the Single-AZ ClickOps sizing."
  type        = bool
  default     = false
}

variable "deletion_protection" {
  description = "Keep enabled during use; disable in a separately reviewed apply before intentional teardown."
  type        = bool
  default     = true
}

variable "final_snapshot_identifier" {
  description = "Unique final snapshot identifier; null uses the stable name prefix plus -postgres-final."
  type        = string
  default     = null

  validation {
    condition     = var.final_snapshot_identifier == null ? true : can(regex("^[a-z][a-z0-9-]{0,254}$", var.final_snapshot_identifier)) && !endswith(var.final_snapshot_identifier, "-") && length(regexall("--", var.final_snapshot_identifier)) == 0
    error_message = "Use an AWS-valid lowercase snapshot identifier without consecutive or trailing hyphens."
  }
}

variable "tags" {
  description = "Common resource tags supplied by the application root."
  type        = map(string)
  default     = {}
}
