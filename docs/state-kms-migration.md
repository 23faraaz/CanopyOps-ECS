# Customer-managed KMS for state

The bootstrap root now creates a retained symmetric KMS key and alias, enables automatic rotation, and sets the state bucket default encryption to SSE-KMS. Versioning, public-access blocks and native state locking stay enabled. The key has prevent_destroy and a 30-day deletion window; it is outside application destroy scope. KMS key storage/requests add ongoing charges.

## 1. Prepare access before changing encryption

Choose an existing stable IAM user or role ARN for `state_kms_admin_principal_arns`, including the identity applying bootstrap. Use IAM user/role ARNs (`arn:aws:iam::...:user/...` or `arn:aws:iam::...:role/...`), not temporary `arn:aws:sts::...:assumed-role/...` sessions. You can find the applying identity in IAM; do not share credentials. No role is guessed or discovered by reading your local AWS profile.

Add every existing backend/CI operator role that needs state access to `state_kms_role_arns`. Recovery roles are included automatically. These inputs name existing roles; the configuration does not create them. Verify IAM policies, permission boundaries and SCPs allow required KMS/S3 actions before switching. The bootstrap operator needs key creation/alias management and bucket configuration permissions. Key-use roles need Encrypt, Decrypt and GenerateDataKey on this key as applicable, alongside their existing narrowly scoped S3 access. Keep the ECR-only publisher out of this list.

Key policy permits only named roles to use the key through London S3, with encryption contexts restricted to the exact state/lock paths and ci-plans prefix. S3 Bucket Keys stay disabled to preserve per-object context. Account recovery can repair key policy; direct key-use permission is separate from key administration.

## 2. Review the first bootstrap plan

From your authenticated WSL terminal, replacing the public role placeholders with existing approved identities:

```bash
AWS_PROFILE=canopy-terraform terraform -chdir=infra/bootstrap plan \
  -var='state_bucket_name=canopyops-ecsv1-tfstate-667819981432' \
  -var='state_kms_admin_principal_arns=["arn:aws:iam::667819981432:role/YOUR_BOOTSTRAP_ROLE"]' \
  -var='state_kms_role_arns=["arn:aws:iam::667819981432:role/YOUR_BACKEND_ROLE"]' \
  -var='enforce_state_kms_writes=false' \
  -out=state-kms.tfplan
```

For the unchanged existing bucket, expect two additions (key and alias), one encryption update and no destroys. Stop on bucket replacement, state-key changes or unexpected deletions. Review the saved plan before applying. Keep the same role lists in your ordinary deployment inputs on subsequent operations; never ask the assistant to read private input files.

The first apply leaves explicit KMS-only write enforcement OFF. Terraform's currently configured SSE-S3 backend can finish writing its own state safely; other clients can still explicitly use SSE-S3 until phase 4. Default encryption applies only when a writer omits an encryption header. This temporary compatibility phase is not the final enforcement state.

## 3. Configure every backend and CI client

After the reviewed apply, retrieve only the public key ARN:

```bash
AWS_PROFILE=canopy-terraform terraform -chdir=infra/bootstrap output -raw state_kms_key_arn
```

For each root, run init -reconfigure with its existing bucket/key/region plus `-backend-config='kms_key_id=<KEY_ARN>'`. Do not change backend location or start empty state:

| Root | Existing key |
| --- | --- |
| infra/bootstrap | bootstrap/terraform.tfstate |
| infra/registry | registry/terraform.tfstate |
| infra | application/terraform.tfstate |

Example for the application root:

```bash
AWS_PROFILE=canopy-terraform terraform -chdir=infra init -reconfigure -input=false \
  -backend-config='bucket=canopyops-ecsv1-tfstate-667819981432' \
  -backend-config='key=application/terraform.tfstate' \
  -backend-config='region=eu-west-2' \
  -backend-config='kms_key_id=<KEY_ARN>'
```

Repeat for bootstrap and registry using their exact keys. Preserve encrypt=true and use_lockfile=true. Configure the GitHub repository variable TF_STATE_KMS_KEY_ARN with the full ARN. The composite setup action supplies it to backend init; saved-plan uploads explicitly request the same KMS key. OIDC roles must already be included in the key policy and have compatible IAM permissions before these jobs run. KMS rotation keeps the key ARN stable.

Privately verify each root can read state and create/remove its own lock and that new test writes/plan uploads use this key. Check S3 object encryption metadata only; do not print state or secret values. Copy/restore operations must also specify this key. Do not rerun init -migrate-state or remove state to work around an access error.

## 4. Enforce the selected key

Only after every backend/client has switched and access has been verified, generate and review another bootstrap plan with the SAME role lists and `enforce_state_kms_writes=true`. Apply it only after review. The bucket policy then rejects missing/non-KMS encryption headers and other KMS keys. Future bootstrap operations must retain this flag and role lists in owner-managed inputs; the safe migration default is false, not a permanent recommendation.

Existing SSE-S3 objects and historical versions are not re-encrypted by changing bucket defaults. New writes use KMS after clients switch. Keep version recovery intact; do not rewrite or delete historical state just to satisfy a scan. If complete historical re-encryption is required, plan it separately with a verified recovery path.

ALB log delivery stays SSE-S3 because AWS supports only that option. Its separate compatibility finding is not fixed or suppressed by this migration. The two network exceptions remain scoped and expiring.