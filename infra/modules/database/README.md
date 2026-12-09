# Private PostgreSQL module

`variables.tf` defines subnet/security-group IDs, naming, PostgreSQL version and sizing. `main.tf` creates the RDS subnet/parameter groups, private instance, two log groups and two empty application secret containers. `outputs.tf` exposes the endpoint, port and secret ARNs; it never returns password values. The root configures the AWS provider.

## Defaults and boundaries

- PostgreSQL 17.12, `db.t4g.micro`, 20 GiB encrypted gp3; storage autoscaling disabled.
- Single-AZ, private IPv4 access on 5432 through the supplied PostgreSQL group only. Two subnet IDs must belong to different AZs in the same VPC; root wiring supplies the isolated VPC module outputs. Offline tests cannot confirm live subnet placement.
- RDS creates the `canopy` database and manages the `postgres` administrator password in Secrets Manager. No Terraform password variable, random password resource, secret version or secret-value lookup exists.
- A PostgreSQL 17 parameter group sets `rds.force_ssl=1`. Clients must additionally verify the server certificate/hostname; the application already uses its bundled London CA and `verify-full`.
- Seven days of backups, deletion protection on and a final snapshot required. Automatic minor patches are enabled; major upgrades and paid extended support are disabled.
- PostgreSQL and upgrade logs export to explicit CloudWatch groups retained for seven days. Full SQL statement logging is disabled; error logs can still contain sensitive application information. Do not publish raw logs.

Single-AZ is a cost/availability tradeoff: the subnet group spans two AZs, but there is no standby or automatic database failover. `multi_az = true` is an explicit extra-cost choice, subject to current regional/class support. The configured engine version and class must be checked against London availability before applying.

RDS storage, its master secret and runtime secrets use AWS-managed/default encryption keys; no dedicated customer-managed KMS key is created. CloudWatch uses its default service encryption. This cost-conscious configuration is not a claim of compliance with every security scanner's customer-key or HA controls.

## Example caller

```hcl
module "database" {
  source = "./modules/database"

  name              = var.name_prefix
  subnet_ids        = module.vpc.database_subnet_ids
  security_group_id = module.security.security_group_ids["postgres"]
  tags              = var.tags
}
```

Required inputs: `name`, `subnet_ids`, `security_group_id`. Optional sizing/recovery inputs and defaults are documented in `variables.tf`. Core privacy/encryption/TLS settings are enforced rather than configurable public-access switches.

## Initialization is a separate checkpoint

`<name>/runtime/reader` and `<name>/runtime/writer` are metadata containers only, using a namespace different from the old ClickOps secrets pending deletion. They have no secret versions until an authorized operator populates them outside Terraform. Each must eventually contain a JSON `password` matching its restricted PostgreSQL role. Reader and writer passwords must differ and meet the bootstrap application's length requirements. Do not pass password values through terminal command arguments, Terraform variables or source files.

Terraform does not connect to PostgreSQL or create SQL roles/tables. Keep future application services at zero until an authorized one-off bootstrap task initializes the schema and restricted roles, then a bounded writer proves the data flow. Only the bootstrap execution role receives the master-secret ARN; ordinary API/generator execution roles receive their respective runtime secrets only.

The current application bootstrap intentionally accepts only `canopyops-ecsv1-postgres` in London, database `canopy`, administrator `postgres` and verified TLS. Changing the name prefix or region requires a separate application review, not removal of those guards. The existing local PostgreSQL volume is not used, read or modified by this module.

## Safe teardown and retained costs

Keep deletion protection enabled during use. For an approved teardown, first set `database_deletion_protection = false` at the root and apply that reviewed change. Choose an unused final snapshot name before destroying; the stable default is `<name>-postgres-final`, and repeating a rehearsal can collide with an older snapshot. No `timestamp()` creates drift or changes snapshot names automatically.

RDS automated backups are retained during operation but deleted on teardown; the final snapshot preserves recovery data and continues billing until separately reviewed for removal. Secret containers are scheduled for deletion with a seven-day recovery window. Log groups are destroyed with the stack unless requirements change. Backups, snapshots, secret storage and logs have costs even when application tasks are stopped. Database failover, restore and live TLS/SQL permissions remain unverified by offline tests.

This milestone adds seven Terraform entries: subnet group, parameter group, RDS instance, two log groups and two secret containers. RDS creates its managed master secret internally; it is not a separate Terraform secret-value resource.

References: [AWS PostgreSQL TLS enforcement](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/PostgreSQL.Concepts.General.SSL.html), [provider managed-master-password support](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/db_instance).

## Offline verification

Terraform 1.17.2 / AWS provider 6.75.0 validation passed for this module and its application-root wiring. All seven mock cases passed with networking disabled and fictional inputs: privacy/encryption/managed master credentials, recovery and cost defaults, separate runtime secrets, invalid subnet layout, invalid security-group ID, unreviewed major version and invalid snapshot name. No AWS resource, state, secret value or private variable file was accessed. This is configuration evidence only; live availability, TLS connectivity, recovery and cost checks are still pending.
