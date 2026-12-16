# ALB access logging

Access logging is enabled by default. Unless an existing bucket is explicitly supplied, this module creates a dedicated private S3 bucket in the ALB region, with public access blocked, ACLs disabled, SSE-S3 encryption, versioning and seven-day expiry of current/noncurrent logs. Expired delete markers and incomplete uploads are cleaned up. Lifecycle expiry is asynchronous, not an exact deletion deadline.

Only the ALB delivery service can write through the bucket delivery grant, scoped to the configured region/account and `<name>/AWSLogs/<account>/*`. Non-service requests using insecure transport are denied. Terraform attaches the policy and encryption before enabling ALB logging. API/task roles receive no log-bucket permissions.

AWS supports SSE-S3 for ALB access-log delivery: https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html

An external bucket override remains supported; its owner is responsible for the same policy, region, encryption and retention requirements.

After apply, request the HTTPS app and verify actual log objects arrive under the configured prefix. Configuration alone does not prove delivery. S3 storage/requests incur charges. Logs may contain client IPs and URL/query information; keep secrets out of URLs.

The managed bucket defaults to `force_destroy = false`: Terraform will not silently erase evidence. The manual destroy workflow requires explicit consent before setting `alb_log_force_destroy=true`, which permits deletion of log objects and versions. Before teardown, explicitly decide whether to retain/export logs or authorize emptying this exact bucket, including versions, after ALB removal. Never empty the state bucket. Seven-day lifecycle retention does not guarantee the log bucket is immediately empty at teardown.

This adds seven managed S3 resources to the default application plan (expected total 59 creates if nothing has yet been applied). Regenerate the saved plan; do not apply the old 52-resource plan. No AWS deployment or GitHub push is performed by this source change.