# ECR module

`variables.tf` defines repository naming, common tags and optional retention. `main.tf` creates or manages a private repository with AES256 encryption, immutable tags, scan-on-push, `force_delete = false` and Terraform deletion protection. It creates no public repository policy and stores no registry passwords. `outputs.tf` exposes its name, ARN, URL and a candidate lifecycle policy. The root configures the provider.

## Example

```hcl
module "ecr" {
  source = "../modules/ecr"

  repository_name         = "canopyops-ecsv1/api"
  enable_lifecycle_policy = false
  tags                    = { Project = "canopyops-ecsv1", ManagedBy = "Terraform" }
}
```

If the repository already exists, import it before applying this resource. Encryption changes can require replacement; stop if the plan requests recreation. `prevent_destroy` is a configuration guard, not a universal protection against console/API deletion or removal of the configuration itself.

## Retention and image safety

`enable_lifecycle_policy` defaults to false. The optional policy expires untagged images older than `untagged_retention_days` (7) and images beyond `retained_image_count` (20). The latter selects any tag status, so it can delete tagged releases as well. Counts are manifests/images, not Git commits; image indexes and provenance artifacts affect what is visible in ECR.

Always use ECR's lifecycle-policy preview before enabling this policy and review exact digests, including any running or rollback release. ECR retention does not automatically protect images referenced by ECS task definitions. An image referenced by a manifest list cannot expire until that manifest list is removed. The policy JSON output is a preview candidate only and does not itself enable cleanup. Existing policies must be inventoried/imported deliberately before enabling Terraform management; disabling this resource later removes only its policy, not images already deleted by ECR.

Scan-on-push requests a scan, not a successful vulnerability gate. Native scan completion/findings and the exact deployment digest still need verification before release. Registry-wide enhanced-scanning configuration can affect scanning behaviour and is not changed by this module.

Required input: `repository_name`. Optional: `enable_lifecycle_policy`, `retained_image_count`, `untagged_retention_days`, `tags`. Outputs: `repository_name`, `repository_arn`, `repository_url`, `lifecycle_policy_preview`.

References: [ECR lifecycle behaviour](https://docs.aws.amazon.com/AmazonECR/latest/userguide/LifecyclePolicies.html), [preview before enabling cleanup](https://docs.aws.amazon.com/AmazonECR/latest/userguide/lpp_creation.html).
