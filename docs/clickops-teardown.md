# ClickOps rehearsal teardown

On 8 December 2026, after the HTTPS demo and successful redeployment screenshots were captured, the owner approved CLI teardown of the ECSv1 rehearsal. This completes the manual deployment exercise; Terraform and automated pipelines remain the next stage.

## Removed

- Scaled the API service to zero and deleted it. No running tasks remained in the cluster.
- Deleted the application load balancer, its listeners and API target group.
- Deleted the private demo RDS instance without a final snapshot, including automated backups. The cloud database held synthetic rehearsal data; the existing local PostgreSQL volume was not touched.
- Deleted the database subnet group, three execution roles and their policies, and the application CloudWatch log group.
- Scheduled the reader and writer secrets for deletion with a seven-day recovery window. Their values were never retrieved or displayed.
- Deleted the four subnets, custom route table, internet gateway and three application security groups, then the custom VPC.
- Removed the two unused ECSv1 security groups mistakenly created in the default VPC, after checking that neither had a network interface attached.
- Deregistered the remaining active ECSv1 task definition.
- Removed only the apex A alias that pointed at the deleted ECSv1 ALB.

## Preserved

The local application, database volume, original screenshots, ECR repository/images, remote-state bucket, Route 53 hosted zone/delegation, ACM certificate and default VPC were preserved. The pre-existing, empty `canopyops-demo` ECS cluster was retained. The older analytics DNS record was outside this rehearsal and was not changed.

The teardown used the existing AWS profile internally. No credential stores, secret values, private variable files, Terraform state or saved plans were opened.

Retaining DNS, ECR and other foundation resources can still incur charges. This is a scoped rehearsal cleanup, not a claim that the entire AWS account has no billable resources. Historical ECS task and deployment records can also remain visible after deletion.

## Next milestone

Recreate the reviewed design incrementally using Terraform modules, with remote state and locking first. Then implement the image, deploy and destroy pipelines and capture their successful runs. The existing ClickOps screenshots demonstrate the manual deployment only.
