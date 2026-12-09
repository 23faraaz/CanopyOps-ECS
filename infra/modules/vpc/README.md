# VPC module

Creates one IPv4 VPC, named public/database subnets, an internet gateway, separate public and isolated database routing, explicit subnet associations and a default security group with no rules. There is no NAT gateway. The caller configures the AWS provider; this module does not contain credentials or provider configuration.

## Files

- `variables.tf`: typed inputs and validation; rejects overlapping subnet numbers and a single-AZ layout.
- `main.tf`: AWS resources. `for_each` gives subnets stable addresses such as `aws_subnet.this["public-a"]`.
- `outputs.tf`: IDs and derived CIDRs consumed by security, ALB, RDS and ECS modules.
- `versions.tf`: Terraform and AWS provider requirements.
- `tests/network.tftest.hcl`: mocked, credential-free contract checks; not a live deployment test.

## Example root call

```hcl
module "vpc" {
  source = "./modules/vpc"

  name           = "canopyops-ecsv1"
  vpc_cidr       = "10.42.0.0/16"
  subnet_newbits = 8
  tags           = { Project = "canopyops-ecsv1", ManagedBy = "Terraform" }

  subnets = {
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
```

For a `/16` VPC, adding eight prefix bits gives `/24` subnets. Numbers 0, 1, 20 and 21 produce `10.42.0.0/24`, `10.42.1.0/24`, `10.42.20.0/24` and `10.42.21.0/24`. Unique equal-sized blocks cannot overlap. Change those ordinary values at the root, not inside the module. The caller must use AZs from its provider region and check that this VPC range suits its wider network.

Public means the subnet has a route to the internet gateway. Automatic public-IP assignment stays off; the future ECS service must explicitly enable a public IP for this no-NAT design. Security groups will allow the application port only from the ALB. Two database subnets meet RDS subnet-group placement requirements; they do not make a Single-AZ database highly available.

`aws_default_security_group` manages the default group belonging to this newly created VPC and removes its permissive initial rules. It does not modify the account's existing default VPC.

## Inputs and outputs

Required inputs: `name`, `vpc_cidr`, `subnets`. Optional: `subnet_newbits` (8) and `tags` (empty map). A subnet supplies its `availability_zone`, unique `netnum` and `tier` (`public` or `database`). Both tiers need at least two distinct AZs.

Outputs: `vpc_id`, `public_subnet_ids`, `database_subnet_ids`, `subnet_cidrs`, `public_route_table_id`, `database_route_table_id`.

No root module call, AWS plan or apply is added by this module alone. Flow logging and the separate application security groups have not yet been implemented; static/mock checks do not establish a secure live deployment.
