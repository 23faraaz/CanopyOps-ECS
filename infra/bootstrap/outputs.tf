output "state_bucket_name" {
  description = "Bucket name for the S3 backend configuration."
  value       = aws_s3_bucket.state.id
}

output "state_bucket_arn" {
  description = "Bucket ARN for scoped access policies."
  value       = aws_s3_bucket.state.arn
}
