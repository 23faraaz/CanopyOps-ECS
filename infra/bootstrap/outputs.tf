output "state_bucket_name" {
  description = "Bucket name for the S3 backend configuration."
  value       = aws_s3_bucket.state.id
}

output "state_bucket_arn" {
  description = "Bucket ARN for scoped access policies."
  value       = aws_s3_bucket.state.arn
}

output "state_kms_key_arn" {
  description = "Configure all S3 backends and the GitHub variable TF_STATE_KMS_KEY_ARN with this key ARN."
  value       = aws_kms_key.state.arn
}