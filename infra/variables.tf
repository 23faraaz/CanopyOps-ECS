variable "aws_region" {
  description = "AWS Region for the ECSv1 infrastructure."
  type        = string
  default     = "eu-west-2"
}

variable "aws_account_id" {
  description = "Expected AWS account; the provider refuses other accounts. This is not a credential."
  type        = string
  default     = "667819981432"

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a twelve-digit AWS account ID."
  }
}

variable "name_prefix" {
  description = "Consistent prefix for the rebuilt application resources."
  type        = string
  default     = "canopyops-ecsv1"
}

variable "vpc_cidr" {
  description = "IPv4 range for the application VPC; validated by the VPC module."
  type        = string
  default     = "10.42.0.0/16"
}

variable "subnet_newbits" {
  description = "Additional subnet prefix bits; eight gives /24 subnets inside this /16 VPC."
  type        = number
  default     = 8
}

variable "subnets" {
  description = "Named subnet layout passed to the reusable VPC module."
  type = map(object({
    availability_zone = string
    netnum            = number
    tier              = string
  }))

  default = {
    public-a = {
      availability_zone = "eu-west-2a"
      netnum            = 0
      tier              = "public"
    }
    public-b = {
      availability_zone = "eu-west-2b"
      netnum            = 1
      tier              = "public"
    }
    database-a = {
      availability_zone = "eu-west-2a"
      netnum            = 20
      tier              = "database"
    }
    database-b = {
      availability_zone = "eu-west-2b"
      netnum            = 21
      tier              = "database"
    }
  }
}

variable "tags" {
  description = "Common tags for all application resources."
  type        = map(string)
  default = {
    Project     = "canopyops-ecsv1"
    Environment = "demo"
    ManagedBy   = "Terraform"
  }
}

variable "database_engine_version" {
  description = "PostgreSQL 17 minor version; verify London availability before apply."
  type        = string
  default     = "17.12"
}

variable "database_instance_class" {
  description = "Instance class for the reviewed rehearsal sizing."
  type        = string
  default     = "db.t4g.micro"
}

variable "database_allocated_storage" {
  description = "Allocated gp3 storage in GiB; autoscaling is disabled."
  type        = number
  default     = 20
}

variable "database_multi_az" {
  description = "Opt into a paid standby only after a cost/availability review."
  type        = bool
  default     = false
}

variable "database_deletion_protection" {
  description = "Keep enabled until a separately approved teardown-preparation apply."
  type        = bool
  default     = true
}

variable "database_final_snapshot_identifier" {
  description = "Unused final snapshot name for teardown; null uses the stable name-prefix default."
  type        = string
  default     = null
}

variable "domain_name" {
  description = "Application hostname inside the existing delegated Route 53 zone."
  type        = string
  default     = "tm.canopyops.faraazmo.co.uk"
}

variable "hosted_zone_id" {
  description = "Existing public application zone; this ID is metadata, not a credential."
  type        = string
  default     = "Z04944632GJ89SE2C3524"
}

variable "alb_deletion_protection" {
  description = "Keep enabled until a separately approved teardown-preparation apply."
  type        = bool
  default     = true
}

variable "alb_access_log_bucket" {
  description = "Optional approved same-region S3 log bucket; null creates a private encrypted bucket with seven-day log expiry."
  type        = string
  default     = null
}

variable "ecr_repository_name" {
  description = "Retained repository managed by the independent registry state."
  type        = string
  default     = "canopyops-ecsv1/api"
}

variable "application_image_digest" {
  description = "Last ClickOps runnable amd64 digest, verified on 8 December; recheck availability and native scan before release."
  type        = string
  default     = "sha256:78f9867896b0f6af45fe06e8f72decfdaf9d58fcda18c65616aaefd789491053"
}

variable "enable_database_bootstrap" {
  description = "Provision the one-off initialization definition/role for the first deployment; disable after successful initialization. Does not run a task."
  type        = bool
  default     = true
}

variable "api_desired_count" {
  description = "API task count: zero until initialization is verified and bootstrap access is removed."
  type        = number
  default     = 0
}

variable "database_initialized" {
  description = "Owner attestation that schema, SQL roles and grants were verified."
  type        = bool
  default     = false
}

variable "runtime_secrets_ready" {
  description = "Owner attestation that reader/writer secret values are populated and match the SQL roles."
  type        = bool
  default     = false
}

variable "generator_cycles" {
  description = "Bounded synthetic writer cycles; zero/continuous runs are disallowed."
  type        = number
  default     = 12
}

variable "generator_interval_seconds" {
  description = "Delay between synthetic cycles; total configured run is limited to thirty minutes."
  type        = number
  default     = 5
}

variable "alb_log_force_destroy" {
  description = "Allow deletion of access-log objects/versions only during an explicitly approved teardown."
  type        = bool
  default     = false
}