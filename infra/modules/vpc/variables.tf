variable "name" {
  description = "Name prefix for the VPC and its networking resources."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,39}$", var.name))
    error_message = "Use a lowercase name of 3 to 40 letters, numbers and hyphens, starting with a letter."
  }
}

variable "vpc_cidr" {
  description = "IPv4 CIDR for the VPC, between /16 and /24."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr)) && try(tonumber(split("/", var.vpc_cidr)[1]) >= 16 && tonumber(split("/", var.vpc_cidr)[1]) <= 24, false)
    error_message = "Provide a valid IPv4 VPC CIDR with a prefix between /16 and /24."
  }
}

variable "subnet_newbits" {
  description = "Bits added to the VPC prefix for every subnet; /16 plus 8 creates /24 subnets."
  type        = number
  default     = 8

  validation {
    condition     = var.subnet_newbits == floor(var.subnet_newbits) && var.subnet_newbits >= 1 && var.subnet_newbits <= 12
    error_message = "subnet_newbits must be a whole number between 1 and 12."
  }

  validation {
    condition     = try(tonumber(split("/", var.vpc_cidr)[1]) + var.subnet_newbits <= 28, false)
    error_message = "The resulting subnet prefix must not be smaller than AWS's /28 subnet limit."
  }
}

variable "subnets" {
  description = "Named subnets: tier is public or database, netnum selects a unique equal-sized block inside the VPC."
  type = map(object({
    availability_zone = string
    netnum            = number
    tier              = string
  }))

  validation {
    condition = alltrue([
      for name, subnet in var.subnets : can(regex("^[a-z][a-z0-9-]+$", name)) && contains(["public", "database"], subnet.tier) && can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+[a-z]$", subnet.availability_zone))
    ])
    error_message = "Use named subnets, standard AZ names and a tier of public or database."
  }

  validation {
    condition = alltrue([
      for subnet in values(var.subnets) : subnet.netnum == floor(subnet.netnum) && subnet.netnum >= 0 && subnet.netnum < pow(2, var.subnet_newbits)
    ]) && length(distinct([for subnet in values(var.subnets) : subnet.netnum])) == length(var.subnets)
    error_message = "Subnet numbers must be distinct non-negative integers that fit within subnet_newbits."
  }

  validation {
    condition = alltrue([
      for tier in ["public", "database"] : length(toset([
        for subnet in values(var.subnets) : subnet.availability_zone if subnet.tier == tier
      ])) >= 2
    ])
    error_message = "Both public and database subnets must span at least two Availability Zones."
  }
}

variable "tags" {
  description = "Common tags supplied by the root module."
  type        = map(string)
  default     = {}
}
