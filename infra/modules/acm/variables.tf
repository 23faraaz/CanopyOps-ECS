variable "domain_name" {
  description = "Single lowercase public hostname for the application; wildcard/SAN certificates are outside this module's scope."
  type        = string

  validation {
    condition     = length(var.domain_name) <= 253 && can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?([.][a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$", var.domain_name))
    error_message = "Provide a lowercase DNS hostname without wildcard, scheme, path or trailing dot."
  }
}

variable "hosted_zone" {
  description = "Existing-zone metadata read by the root: ID, DNS name and public/private status."
  type = object({
    id           = string
    name         = string
    private_zone = bool
  })

  validation {
    condition     = can(regex("^Z[A-Z0-9]{4,31}$", var.hosted_zone.id))
    error_message = "Provide a Route 53 zone ID beginning with Z, without /hostedzone/."
  }

  validation {
    condition     = length(trimsuffix(var.hosted_zone.name, ".")) > 0
    error_message = "The selected hosted zone must have a DNS name."
  }
}

variable "tags" {
  description = "Common certificate tags supplied by the application root."
  type        = map(string)
  default     = {}
}
