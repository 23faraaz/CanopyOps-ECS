mock_provider "aws" {
  override_during = plan

  mock_resource "aws_vpc" {
    defaults = { id = "vpc-fictional" }
  }

  override_resource {
    target = aws_route_table.public
    values = { id = "rtb-public-fictional" }
  }

  override_resource {
    target = aws_route_table.database
    values = { id = "rtb-database-fictional" }
  }
}

variables {
  name     = "canopyops-test"
  vpc_cidr = "10.42.0.0/16"
  subnets = {
    public-a   = { availability_zone = "eu-west-2a", netnum = 0, tier = "public" }
    public-b   = { availability_zone = "eu-west-2b", netnum = 1, tier = "public" }
    database-a = { availability_zone = "eu-west-2a", netnum = 20, tier = "database" }
    database-b = { availability_zone = "eu-west-2b", netnum = 21, tier = "database" }
  }
}

run "routing_and_isolation" {
  command = plan

  assert {
    condition = alltrue([
      for name in ["database-a", "database-b"] : aws_route_table_association.subnet[name].route_table_id == "rtb-database-fictional"
    ]) && aws_route.internet.route_table_id == "rtb-public-fictional" && aws_route.internet.destination_cidr_block == "0.0.0.0/0"
    error_message = "Database subnets must not inherit the public internet route."
  }

  assert {
    condition = alltrue([
      for name in ["public-a", "public-b"] : aws_route_table_association.subnet[name].route_table_id == "rtb-public-fictional"
    ]) && alltrue([for subnet in aws_subnet.this : !subnet.map_public_ip_on_launch])
    error_message = "Public routing must be explicit; automatic public-IP assignment must stay off."
  }

  assert {
    condition     = toset(keys(output.public_subnet_ids)) == toset(["public-a", "public-b"]) && toset(keys(output.database_subnet_ids)) == toset(["database-a", "database-b"])
    error_message = "Subnet outputs must separate public and database IDs."
  }

  assert {
    condition     = output.subnet_cidrs["database-a"] == "10.42.20.0/24" && output.subnet_cidrs["public-b"] == "10.42.1.0/24" && length(aws_default_security_group.this.ingress) == 0 && length(aws_default_security_group.this.egress) == 0
    error_message = "CIDR derivation and default-group restrictions must remain intact."
  }
}

run "overlapping_numbers_rejected" {
  command = plan
  variables {
    subnets = {
      public-a   = { availability_zone = "eu-west-2a", netnum = 0, tier = "public" }
      public-b   = { availability_zone = "eu-west-2b", netnum = 0, tier = "public" }
      database-a = { availability_zone = "eu-west-2a", netnum = 20, tier = "database" }
      database-b = { availability_zone = "eu-west-2b", netnum = 21, tier = "database" }
    }
  }
  expect_failures = [var.subnets]
}

run "single_az_rejected" {
  command = plan
  variables {
    subnets = {
      public-a   = { availability_zone = "eu-west-2a", netnum = 0, tier = "public" }
      public-b   = { availability_zone = "eu-west-2a", netnum = 1, tier = "public" }
      database-a = { availability_zone = "eu-west-2a", netnum = 20, tier = "database" }
      database-b = { availability_zone = "eu-west-2a", netnum = 21, tier = "database" }
    }
  }
  expect_failures = [var.subnets]
}

run "invalid_vpc_cidr_rejected" {
  command = plan
  variables {
    vpc_cidr = "not-a-cidr"
  }
  expect_failures = [var.vpc_cidr]
}

run "unknown_tier_rejected" {
  command = plan
  variables {
    subnets = {
      public-a   = { availability_zone = "eu-west-2a", netnum = 0, tier = "public" }
      public-b   = { availability_zone = "eu-west-2b", netnum = 1, tier = "public" }
      database-a = { availability_zone = "eu-west-2a", netnum = 20, tier = "database" }
      database-b = { availability_zone = "eu-west-2b", netnum = 21, tier = "unknown" }
    }
  }
  expect_failures = [var.subnets]
}
