"""Read-only teardown checks. Capture all AWS metadata; emit no identifiers or secrets."""
import json
import os
import re
import subprocess

ACCOUNT = "667819981432"
REGION = "eu-west-2"
STACK = "canopyops-ecsv1"
STATE_BUCKET = f"{STACK}-tfstate-{ACCOUNT}"


def aws(service, operation, *args, missing=None):
    result = subprocess.run(
        ["aws", service, operation, *args, "--region", REGION,
         "--output", "json", "--no-cli-pager"], capture_output=True, check=False,
    )
    if result.returncode:
        # Absence is accepted only for an exact AWS error code, never AccessDenied.
        error = result.stderr.decode(errors="replace")
        if missing and re.search(r"\(" + re.escape(missing) + r"\)", error):
            return None
        raise RuntimeError(f"Read-only {service}/{operation} verification failed; diagnose privately")
    return json.loads(result.stdout)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def foundations():
    # Check before each apply and after destruction; no foundation write actions.
    require(aws("s3api", "get-bucket-versioning", "--bucket", STATE_BUCKET).get("Status") == "Enabled",
            "Retained state bucket versioning is not enabled")
    rules = aws("s3api", "get-bucket-encryption", "--bucket", STATE_BUCKET)["ServerSideEncryptionConfiguration"]["Rules"]
    require(any(rule.get("ApplyServerSideEncryptionByDefault", {}).get("KMSMasterKeyID") == os.environ["TF_STATE_KMS_KEY_ARN"]
                and rule["ApplyServerSideEncryptionByDefault"].get("SSEAlgorithm") == "aws:kms" for rule in rules),
            "Retained state bucket encryption does not match the approved key")
    public_access = aws("s3api", "get-public-access-block", "--bucket", STATE_BUCKET)["PublicAccessBlockConfiguration"]
    require(all(public_access.get(key) is True
                for key in ["BlockPublicAcls", "IgnorePublicAcls", "BlockPublicPolicy", "RestrictPublicBuckets"]),
            "Retained state bucket public access protection is incomplete")
    key = os.environ["TF_STATE_KMS_KEY_ARN"]
    require(aws("kms", "describe-key", "--key-id", key)["KeyMetadata"]["KeyState"] == "Enabled",
            "Retained KMS key is not enabled")
    require(aws("kms", "get-key-rotation-status", "--key-id", key)["KeyRotationEnabled"] is True,
            "Retained KMS key rotation is not enabled")
    repository = aws("ecr", "describe-repositories", "--repository-names", f"{STACK}/api")["repositories"]
    require(len(repository) == 1 and repository[0]["imageTagMutability"] == "IMMUTABLE",
            "Retained ECR repository is missing or mutable")
    provider = aws("iam", "get-open-id-connect-provider", "--open-id-connect-provider-arn",
                   f"arn:aws:iam::{ACCOUNT}:oidc-provider/token.actions.githubusercontent.com")
    require("sts.amazonaws.com" in provider["ClientIDList"], "Retained OIDC audience is missing")
    for suffix in ["ecr-publish", "terraform-plan", "terraform-deploy", "terraform-destroy"]:
        aws("iam", "get-role", "--role-name", f"{STACK}-{suffix}")


def prepared():
    # A zero-sized service does not stop standalone writers/bootstrap tasks.
    for status in ["RUNNING", "PENDING"]:
        tasks = aws("ecs", "list-tasks", "--cluster", STACK, "--desired-status", status)
        require(not tasks.get("taskArns"), "Application tasks remain; stop separately approved standalone tasks before continuing")


def managed(module):
    for resource in module.get("resources", []):
        if resource.get("mode") == "managed":
            yield resource
    for child in module.get("child_modules", []):
        yield from managed(child)


def removed(plan):
    # Check state privately, then check the actual AWS resources from the saved plan.
    state = subprocess.run(["terraform", "-chdir=infra", "show", "-json"], capture_output=True, check=False)
    require(state.returncode == 0, "Unable to verify application state privately")
    require(not list(managed(json.loads(state.stdout).get("values", {}).get("root_module", {}))),
            "Managed application resources remain in Terraform state")
    changes = plan.get("resource_changes", [])
    for change in changes:
        if change["change"]["actions"] != ["delete"]:
            continue
        before = change["change"]["before"]
        kind = change["type"]
        response = None
        if kind == "aws_vpc":
            response = aws("ec2", "describe-vpcs", "--filters", f"Name=vpc-id,Values={before['id']}")["Vpcs"]
        elif kind == "aws_db_instance":
            response = aws("rds", "describe-db-instances", "--db-instance-identifier", before["identifier"], missing="DBInstanceNotFound")
            snapshot = aws("rds", "describe-db-snapshots", "--db-snapshot-identifier", before["final_snapshot_identifier"])["DBSnapshots"]
            require(len(snapshot) == 1 and snapshot[0]["Status"] == "available"
                    and snapshot[0]["Encrypted"] is True and snapshot[0]["SnapshotType"] == "manual"
                    and snapshot[0]["DBInstanceIdentifier"] == before["identifier"],
                    "Final encrypted RDS snapshot is not available")
        elif kind == "aws_db_subnet_group":
            response = aws("rds", "describe-db-subnet-groups", "--db-subnet-group-name", before["name"], missing="DBSubnetGroupNotFoundFault")
        elif kind == "aws_db_parameter_group":
            response = aws("rds", "describe-db-parameter-groups", "--db-parameter-group-name", before["name"], missing="DBParameterGroupNotFound")
        elif kind == "aws_lb":
            response = aws("elbv2", "describe-load-balancers", "--load-balancer-arns", before["arn"], missing="LoadBalancerNotFound")
        elif kind == "aws_lb_target_group":
            response = aws("elbv2", "describe-target-groups", "--target-group-arns", before["arn"], missing="TargetGroupNotFound")
        elif kind == "aws_ecs_cluster":
            clusters = aws("ecs", "describe-clusters", "--clusters", before["arn"])
            require(all(failure.get("reason") == "MISSING" for failure in clusters.get("failures", [])), "Unexpected ECS discovery failure")
            response = [cluster for cluster in clusters["clusters"] if cluster["status"] != "INACTIVE"]
        elif kind == "aws_iam_role":
            response = aws("iam", "get-role", "--role-name", before["name"], missing="NoSuchEntity")
        elif kind == "aws_acm_certificate":
            response = aws("acm", "describe-certificate", "--certificate-arn", before["arn"], missing="ResourceNotFoundException")
        elif kind == "aws_cloudwatch_log_group":
            response = [group for group in aws("logs", "describe-log-groups", "--log-group-name-prefix", before["name"])["logGroups"] if group["logGroupName"] == before["name"]]
        elif kind == "aws_s3_bucket":
            response = aws("s3api", "get-bucket-location", "--bucket", before["bucket"], missing="NoSuchBucket")
        elif kind == "aws_route53_record":
            records = aws("route53", "list-resource-record-sets", "--hosted-zone-id", before["zone_id"])["ResourceRecordSets"]
            response = [record for record in records if record["Name"].rstrip(".") == before["name"].rstrip(".") and record["Type"] == before["type"]]
        elif kind == "aws_secretsmanager_secret":
            secret = aws("secretsmanager", "describe-secret", "--secret-id", before["arn"], missing="ResourceNotFoundException")
            require(secret is None or secret.get("DeletedDate"), "Runtime secret is not scheduled for recovery-window deletion")
        # VPC removal proves its subnets, routes and SGs are gone. ALB removal
        # covers listeners. Task-definition metadata intentionally uses skip_destroy.
        require(not response, "An application resource remains after destruction")
