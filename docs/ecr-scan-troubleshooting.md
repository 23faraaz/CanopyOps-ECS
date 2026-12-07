# ECR image scan troubleshooting: 7 December 2026

## What failed

The first image published to `canopyops-ecsv1/api` in London was tagged `3b0fd1fc8c48`. Its runnable manifest was:

```text
sha256:288b47f760724a6092ae5df34930470d36cc62ab201527613f838a1cf352b5db
```

The completed native ECR scan reported four HIGH findings, one MEDIUM finding and one UNDEFINED finding. The HIGH findings were CVE-2026-84786, CVE-2026-107494 and CVE-2026-121482 against OpenSSL `3.5.9-r2`, and CVE-2026-140044 against BusyBox `1.37.0-r31`. We kept deployment blocked while addressing them.

The existing Docker build had reused cached package-install layers. Allowing newer package revisions in the Dockerfile did not refresh those already-cached layers automatically.

## Troubleshooting and correction

1. Distinguished the tagged image index from its runnable `linux/amd64` manifest and its build-provenance attestation. An index showing "Scan not found" was not the runnable image's scan result; the attestation was not another application image.
2. Read the original runnable manifest's findings. A second manual scan attempt hit the once-per-image-per-24-hours limit; that did not invalidate or clear the completed findings.
3. Queried the Alpine 3.24 package repository from a disposable container without application volumes, secret mounts or AWS credentials. Available packages included OpenSSL libraries `3.5.10-r0` and BusyBox `1.37.0-r32`.
4. Updated the Dockerfile's minimum versions for `libcrypto3`, `libssl3`, `busybox` and `busybox-binsh`. The changed install instruction invalidated that build layer. We retained the pinned base-image digest and hash-locked Python dependencies.
5. Built a candidate and checked OpenSSL 3.5.10, UID 10001, the health handler, readiness-route registration, PostgreSQL driver imports and SQLite exclusion. These were basic isolated runtime checks, not a database integration test of the patched image.
6. Committed the change as [`944755a57221`](https://github.com/23faraaz/CanopyOps-ECS/commit/944755a57221), built `canopyops-ecs:944755a57221`, and published it under that new immutable tag. We did not overwrite the original release or suppress findings.
7. Opened the new runnable manifest and checked its completed native ECR scan.

## Verified result

| Field | Recorded evidence |
| --- | --- |
| Repository | `canopyops-ecsv1/api` |
| Region | `eu-west-2` |
| Source / image tag | `944755a57221` |
| Runnable manifest | `sha256:894c325699742fdceb5877f3e44050c358bff04882b51cd93d004ce77aa9777e` |
| Pushed | 7 December 2026, 15:46:15 UTC |
| Scan completed / vulnerability source updated | 7 December 2026, 15:46:23 UTC |
| Status | Complete |
| CRITICAL / HIGH / MEDIUM / LOW / INFO | 0 / 0 / 0 / 0 / 0 |
| Displayed image size | 36.33 MB |

![Native ECR scan for the patched runnable image, showing its digest, timestamp and zero displayed severity counts](evidence/ecr-patched-scan-2026-12-07.png)

The screenshot is the original supplied console capture. Its child manifest has no direct tag; the release tag belongs to its parent index. The digest binds this evidence to the runnable artifact built for the patched release.

This is a point-in-time native ECR scan result, not a guarantee that the application has no vulnerabilities. It does not prove an ECS deployment, HTTPS availability or a successful CI/CD pipeline. The existing local application and PostgreSQL volume were not replaced during this fix.
