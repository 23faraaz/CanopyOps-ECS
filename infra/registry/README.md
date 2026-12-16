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

## GitHub image publishing

`github.tf` keeps publishing access with the retained registry. The role uses short-lived OIDC credentials, trusts only this repository's main branch, and can upload/inspect images in this ECR repository. It cannot deploy ECS, access database secrets, delete images or change Terraform state.

The account may already have a GitHub OIDC provider. Check its public metadata yourself before planning:

```bash
aws iam get-open-id-connect-provider \
  --open-id-connect-provider-arn arn:aws:iam::667819981432:oidc-provider/token.actions.githubusercontent.com \
  --profile canopy-terraform \
  --query '{URL:Url,Audiences:ClientIDList}' --output json --no-cli-pager
```

If present, leave `create_github_oidc_provider=false` and confirm `sts.amazonaws.com` is an audience. AccessDenied does not mean absent: correct inventory permissions rather than creating a duplicate. If AWS explicitly returns NoSuchEntity, plan with `-var='create_github_oidc_provider=true'` instead. Keep that choice consistent on later runs; flipping it after creation would attempt to destroy the protected shared provider.

```bash
AWS_PROFILE=canopy-terraform terraform -chdir=infra/registry plan \
  -input=false -out=github-publish.tfplan
```

With an existing imported repository and provider, expect two additions (role and inline policy), no changes/deletions. If explicitly creating the provider, expect three additions. Review all changes before applying; stop on any ECR replacement, image retention change or unrelated modification. No need to import the already-managed ECR repository again.

After the reviewed apply, run `AWS_PROFILE=canopy-terraform terraform -chdir=infra/registry output -raw ecr_publish_role_arn`. Add that ARN in GitHub repository Settings > Secrets and variables > Actions > Variables as `ECR_PUBLISH_ROLE_ARN`. This identifier is not a secret. No AWS access keys belong in GitHub.

The default subject uses the immutable owner/repository ID format documented for repositories created after 15 July 2026. Public GitHub metadata identifies owner 213287679 and repo 1487213499, created 7 December 2026. If this repository is configured to issue legacy subjects, explicitly set `github_oidc_subject` to `repo:23faraaz/CanopyOps-ECS:ref:refs/heads/main`; never broaden it with wildcards to fix an authentication failure. See [GitHub OIDC guidance](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws).

Verify the actual workflow run after merge: lint and both unit-test jobs must pass, then build/push records a SHA tag and digest. Offline tests cannot prove GitHub token issuance, IAM authorization or a successful ECR push. No live AWS setup or GitHub variable mutation is performed by these source changes.