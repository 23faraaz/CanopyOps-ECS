# Retained registry state

This independent root manages the existing `canopyops-ecsv1/api` repository through `../modules/ecr`. It belongs in `registry/terraform.tfstate`, separate from application and bootstrap state. It must survive application teardown.

`main.tf` supplies module inputs. `variables.tf` contains ordinary configuration, not credentials. `providers.tf` selects London, checks the account and sets tags. `backend.tf` enables encrypted S3 state/native locking; `outputs.tf` returns registry identifiers and a candidate retention policy. `versions.tf` declares version constraints.

## Import checkpoint: run yourself

From CanopyOps-ECS in your authenticated WSL terminal:

```bash
AWS_PROFILE=canopy-terraform terraform -chdir=infra/registry init \
  -backend-config='bucket=canopyops-ecsv1-tfstate-667819981432' \
  -backend-config='key=registry/terraform.tfstate' \
  -backend-config='region=eu-west-2'

AWS_PROFILE=canopy-terraform terraform -chdir=infra/registry import \
  'module.ecr.aws_ecr_repository.this' canopyops-ecsv1/api

AWS_PROFILE=canopy-terraform terraform -chdir=infra/registry plan -input=false
```

Import writes the resource association to registry state. It does not push, rebuild or delete images, and does not change repository settings. Do not import the same repository into two active Terraform states. If import reports it is already managed, stop and inspect the ownership rather than running state-removal commands.

Review the plan after import. Zero additions/deletions are expected with retention disabled; changes may be proposed for tags or settings. Do not apply a replacement or recreate the repository. If the repository is missing, stop rather than treating import failure as permission to create a replacement.

No live import, repository inspection or plan has been performed by the coding assistant. The authenticated commands above are for the owner to run; do not share state or secret values. Registry-wide scan settings, existing lifecycle policies and current image digests remain unverified here.

Automatic retention is disabled for the initial import. Before enabling it, inventory the existing policy and use ECR preview to verify no required running/rollback digest will expire. Do not apply a competing lifecycle policy without importing/reviewing an existing one. The [module documentation](../modules/ecr/README.md) explains the candidate rules and limitations.

Commit the generated root `.terraform.lock.hcl` after initialization. Never commit state, private variable files, credential caches or saved plans. The provider package used for offline tests was already verified during its original download; offline fixture lock files are not copied into this root.
