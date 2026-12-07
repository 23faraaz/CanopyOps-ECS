# Private RDS initialization for the ClickOps rehearsal

This is a preparation guide, not evidence of a completed AWS deployment. The tooling has been tested only against a disposable local PostgreSQL 17.12 database. Do not use it against the existing local readings database.

## Prerequisites

Verify that `canopyops-ecsv1-postgres` is Available in eu-west-2, private, encrypted and Single-AZ, with initial database `canopy` and the PostgreSQL security group in the ECSv1 VPC. Confirm its inbound TCP 5432 source is the new application group. Keep the app service stopped until initialization succeeds.

The image includes the public London RDS CA bundle from [AWS's trust store](https://truststore.pki.rds.amazonaws.com/eu-west-2/eu-west-2-bundle.pem). See [AWS's TLS guidance](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/PostgreSQL.Concepts.General.SSL.html). Connections to RDS endpoints require `verify-full`; an explicit weaker TLS mode is rejected. Local Compose connection settings are unchanged.

## Credentials and execution roles

Create two separate Secrets Manager secrets using console-generated passwords, one for `canopy_reader` and one for `canopy_writer`. Each secret should have a JSON key `password` containing a distinct 24-to-128-character password. Do not put values in source, task commands, screenshots or chat. Do not use the RDS administrator credentials for the application.

Use separate execution roles for the privileged bootstrap task and normal application task. Scope secret-value access to the exact secret ARNs needed by each task. Both need repository-scoped ECR pull permissions (registry authorization requires Resource `*`) and CloudWatch stream-write permissions for their log group. The API execution role must not have access to the administrator or writer secrets. The generator task needs only its writer secret. No AWS permissions are needed by the application task role for direct PostgreSQL access.

## One-off bootstrap task

Build and publish the prepared image under a new immutable source-commit tag, then check its native ECR scan before use. Select its exact runnable image digest for the task definition.

Run a separate Fargate task using that image, 0.25 vCPU / 0.5 GiB, public application subnet, explicit public IP enabled, and only the application security group. The RDS database stays in private subnets and has no public IP. Configure CloudWatch logging. Omit an API readiness health check for this one-off command.

Override the container command with:

```text
python,-m,canopy.bootstrap,--initialize
```

The console command field accepts comma-separated arguments. These are nonsecret container settings:

| Variable | Value |
| --- | --- |
| `PGHOST` | Exact endpoint of `canopyops-ecsv1-postgres` |
| `PGPORT` | `5432` |
| `PGDATABASE` | `canopy` |
| `PGUSER` | `postgres` |
| `PGSSLMODE` | `verify-full` |
| `PGSSLROOTCERT` | `/app/canopy/certs/eu-west-2-bundle.pem` |

Inject these through the ECS Secrets Manager integration, selecting the `password` JSON key from each secret:

| Secret environment variable | Source |
| --- | --- |
| `PGPASSWORD` | RDS-managed administrator secret |
| `CANOPY_READER_PASSWORD` | Reader secret |
| `CANOPY_WRITER_PASSWORD` | Writer secret |

Do not set `PGPASSWORD_FILE`: that is the local Compose secret-file mechanism. JSON-key secret injection requires Fargate Linux platform 1.4.0 or later. [AWS instructions](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/secrets-envvar-secrets-manager.html)

The command restricts the endpoint to the named ECSv1 database in London, checks TLS, and creates `canopy.events`, `canopy.states` and reader/writer roles in one transaction. It sends SCRAM password verifiers rather than plaintext application passwords in role SQL. It refuses existing application schemas or role names; it does not drop tables, overwrite readings or rotate existing users. Database diagnostic logging still needs appropriate retention and access controls.

Success requires the task to stop with exit code 0 and this log line:

```text
Fresh canopy schema and restricted reader/writer roles initialized successfully
```

A failure is not permission to rerun against a different endpoint or delete an existing schema. Check the sanitized error type and task networking first. The command suppresses raw exception text to avoid leaking credentials.

## Seed and application tasks

After successful initialization, run a separate finite generator task with `PGUSER=canopy_writer` and only the writer password injected as `PGPASSWORD`. Use the same endpoint, TLS settings and security group. Its command is:

```text
python,-m,canopy.simulator,--cycles,12,--interval,5
```

This creates synthetic cloud demo data; it does not migrate local readings. A continuous producer can be scoped separately if live dashboard readings are required.

The API task uses `PGUSER=canopy_reader` and only its reader password injected as `PGPASSWORD`. Keep the normal API command, expose TCP 8000 to the ALB group only, and use `/health/ready` for the target-group readiness check. Successful TLS and SQL access must be verified against RDS before claiming a working cloud deployment.

## Local verification scope

The integration suite checks the bundled CA parses, RDS settings reject TLS downgrades/local bootstrap targets, local connection defaults remain unchanged, schema initialization succeeds, reader writes and writer deletes/DDL are denied, duplicate processing is idempotent, and rerunning initialization refuses existing objects. It uses a fresh isolated test database, generated test-only passwords, no published database port and no existing volumes. It is not a live RDS TLS test or an AWS IAM test.
