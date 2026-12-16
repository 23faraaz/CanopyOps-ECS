Terraform state bootstrap
This folder creates the private S3 bucket that stores Terraform state. Set it up before deploying the rest of the infrastructure.
What it sets up
- S3 versioning keeps older copies of the state file.
- SSE-S3 encrypts files at rest, and the bucket policy requires HTTPS.
- Public access is blocked and ACLs are disabled.
- prevent_destroy and force_destroy = false help protect the bucket from accidental deletion through Terraform. AWS console and API actions still depend on IAM permissions.
Files
File	Purpose
main.tf	Creates the bucket, its protections and optional recovery permissions.
variables.tf	Defines the bucket name, region, tags, state file paths and recovery roles.
providers.tf	Sets the AWS region and common tags.
outputs.tf	Returns the bucket identifiers.
versions.tf	Sets the Terraform and AWS provider version requirements.


Set up remote state
The first bootstrap run uses local state because the bucket does not exist yet. Once the bucket is ready, configure the S3 backend with use_lockfile = true and migrate the state you want to store there.

The identity running Terraform needs permission to list the relevant S3 path, read and write the state file, and read, write and delete its .tflock file. Keep state files, private inputs and saved plans out of Git.

To check the configuration without deploying anything, run these commands from a separate copy of the bootstrap folder.
terraform init -backend=false
terraform validate
Recover an older state file
Recovery access is off by default. To enable it, add approved IAM role ARNs to state_recovery_role_arns. Use separate roles for recovery and routine CI. The recovery grants let operators check bucket versioning, list versions for the configured state paths, and read or restore those versions. Permanent version deletion requires separate permissions.

An ordinary deletion hides the current file behind a delete marker. Older versions stay available unless someone with the right permissions permanently deletes them. This configuration has no rule that expires older versions.

Before restoring, stop concurrent Terraform runs, make sure you have exclusive access to write to the backend and preserve the current state version. Check the version you want to restore against what is running in AWS. Restoring it creates a new current version and preserves the existing history. Review a fresh terraform plan before applying changes.

Recovery has yet to be tested against AWS.

S3 version recovery · Terraform S3 backend and locking

## Customer-managed state encryption

The state bucket now defaults to a rotating retained CMK. Follow the [staged KMS migration](../../docs/state-kms-migration.md) before applying: explicit administrator/backend roles are required, all clients must reconfigure their existing backend with the key ARN, and KMS-only write enforcement is enabled only after verification. No state contents or credentials need to be shared.
