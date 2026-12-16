# ALB Access Logging — Trivy Encryption Finding

## Incident Summary

- **Date:** 16 December 2026
- **Environment:** CanopyOps ECS demo
- **Affected workflow:** Terraform checks (`infra`)
- **Security scanner:** Trivy v0.76.2
- **Finding:** `AVD-AWS-0132`
- **Severity:** HIGH
- **Status:** Remediation identified; CI verification pending

## Problem

The Terraform CI pipeline failed because Trivy identified that the ALB access-log S3 bucket uses SSE-S3 (`AES256`) rather than SSE-KMS with a customer-managed key.

## Root Cause

Trivy applies a general recommendation that S3 buckets should use customer-managed KMS encryption.

However, AWS Application Load Balancer access-log delivery only supports SSE-S3. Changing the bucket to SSE-KMS would introduce a service compatibility issue.

## Resolution

Retain the existing SSE-S3 encryption configuration and introduce a resource-specific Trivy exception in `infra/modules/alb/logging.tf`.

```hcl
# ALB access-log delivery requires SSE-S3.
#trivy:ignore:AVD-AWS-0132
```

No global security rules or severity thresholds are disabled.

## Compensating Security Controls

- SSE-S3 encryption at rest.
- All public access blocked.
- HTTPS-only access for non-service principals.
- Restricted ALB log delivery permissions.
- S3 bucket ownership enforcement.
- Object versioning enabled.
- Seven-day lifecycle expiration policy.

## Scope of Exception

This exception applies exclusively to the ALB access-log bucket.

Terraform remote state and private CI plan storage continue to use SSE-KMS with a customer-managed KMS key.

## Verification

- Confirm the Terraform security scan passes.
- Confirm ALB access-log delivery remains operational.
- Confirm the Terraform state bucket retains SSE-KMS encryption.

## Lessons Learned

Security scanner findings should be evaluated against service-specific requirements rather than remediated blindly. Where a security exception is necessary, it should be narrowly scoped, justified and documented.

## References

- [AWS — Enable ALB access logging](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html)
- [Trivy — AWS-0132 security finding](https://avd.aquasec.com/misconfig/aws-0132)

Review this exception if AWS introduces SSE-KMS support for ALB access-log delivery.

### Additional Root Cause

Local Trivy scans detected saved Terraform plan snapshots
alongside Terraform source files, producing additional findings
that were not suppressed by source-level annotations.

### Final Resolution

- Introduced a path-specific Trivy YAML exception.
- Restricted source-code scanning to the Terraform scanner.
- Retained HIGH and CRITICAL security thresholds.

### Verification

Local Terraform source scan completed with zero outstanding
HIGH or CRITICAL findings.

GitHub Actions verification remains pending.