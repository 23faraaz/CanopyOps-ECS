"""Keep raw plans private; publish only addresses/actions and verify saved-plan identity."""
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path
from urllib.request import Request, urlopen

BUCKET = "canopyops-ecsv1-tfstate-667819981432"
MODULES = {"vpc", "security", "database", "acm", "alb", "ecs"}


def run(*command):
    result = subprocess.run(command, capture_output=True, check=False)

    if result.returncode:
        operation = command[0]

        if command[0] == "terraform" and len(command) > 2:
            operation = f"terraform {command[2]}"
        elif command[0] == "aws" and len(command) > 2:
            operation = f"aws {command[1]} {command[2]}"

        raise RuntimeError(
            f"{operation} failed with exit code {result.returncode}; "
            "inspect IAM/CloudTrail or diagnose privately"
        )

    return result.stdout


def review(plan, mode):
    rows = []
    allowed_prepare = {
        'module.database.aws_db_instance.this',
        'module.alb.aws_lb.this',
        'module.alb.aws_s3_bucket.access_logs[0]',
        'module.ecs.aws_ecs_service.api',
    }
    for change in plan.get("resource_changes", []):
        actions = change["change"]["actions"]
        if actions in (["no-op"], ["read"]):
            continue
        address = change["address"]
        match = re.match(r"module\.([a-z]+)\.", address)
        if not match or match[1] not in MODULES:
            raise ValueError("Plan includes resources outside the application stack")
        if mode == "destroy" and actions != ["delete"]:
            raise ValueError("Destroy must contain only deletions")
        if mode == "deploy" and "delete" in actions and change["type"] != "aws_ecs_task_definition":
            raise ValueError("Infrastructure deletion/replacement requires separate review")
        if mode == "prepare":
            if actions != ["update"] or address not in allowed_prepare:
                raise ValueError("Teardown preparation must only update deletion safeguards")
            allowed_fields = {"deletion_protection", "enable_deletion_protection", "force_destroy", "final_snapshot_identifier", "desired_count"}
            before, after = change["change"]["before"], change["change"]["after"]
            if any(before.get(k) != after.get(k) for k in set(before) | set(after) if k not in allowed_fields):
                raise ValueError("Teardown preparation contains unrelated changes")
            if address == "module.ecs.aws_ecs_service.api" and after.get("desired_count") != 0:
                raise ValueError("Teardown preparation must stop API tasks")
        if mode == "destroy":
            before = change["change"]["before"]
            if change["type"] == "aws_db_instance" and (
                before.get("deletion_protection") or before.get("skip_final_snapshot")
                or not before.get("final_snapshot_identifier")
            ):
                raise ValueError("RDS requires protection disabled and a final snapshot")
            if change["type"] == "aws_lb" and before.get("enable_deletion_protection"):
                raise ValueError("Disable ALB deletion protection first")
            if change["type"] == "aws_s3_bucket" and not before.get("force_destroy"):
                raise ValueError("Access-log deletion must be explicitly approved")
        rows.append((address, actions))
    return rows


def environment(name):
    # Fail closed if an environment was auto-created without approval protection.
    repo = os.environ["GITHUB_REPOSITORY"]
    request = Request(f"https://api.github.com/repos/{repo}/environments/{name}", headers={
        "Authorization": "Bearer " + os.environ["GH_TOKEN"],
        "Accept": "application/vnd.github+json",
    })
    with urlopen(request, timeout=20) as response:
        settings = json.load(response)
    if name in ("terraform-deploy", "terraform-destroy"):
        if not settings.get("deployment_branch_policy", {}).get("custom_branch_policies"):
            raise ValueError(f"Restrict {name} to the main branch with a custom deployment branch policy")
        branch_request = Request(request.full_url + "/deployment-branch-policies", headers=dict(request.header_items()))
        with urlopen(branch_request, timeout=20) as response:
            branches = json.load(response).get("branch_policies", [])
        if len(branches) != 1 or branches[0].get("name") != "main" or branches[0].get("type", "branch") != "branch":
            raise ValueError(f"Allow only the main branch in {name}")
    if not any(rule.get("type") == "required_reviewers" and rule.get("reviewers")
               for rule in settings.get("protection_rules", [])):
        raise ValueError(f"Configure required reviewers for {name} before running this workflow")


def main():
    operation, value = sys.argv[1:3]
    if operation == "environment":
        environment(value)
        return
    folder = Path(os.environ["RUNNER_TEMP"])
    path = folder / "application.tfplan"
    if operation == "plan":
        mode = value
        key_arn = os.environ.get("TF_STATE_KMS_KEY_ARN", "")
        if not re.fullmatch(r"arn:aws:kms:eu-west-2:667819981432:key/[a-f0-9-]{36}", key_arn):
            raise ValueError("Configure TF_STATE_KMS_KEY_ARN before generating a private plan")
        command = ["terraform", "-chdir=infra", "plan", "-input=false", "-no-color", "-lock-timeout=60s", f"-out={path}"]
        if mode == "destroy":
            command.append("-destroy")
        run(*command)
        plan = json.loads(run("terraform", "-chdir=infra", "show", "-json", str(path)))
        rows = review(plan, mode)
        key = f"ci-plans/{os.environ['GITHUB_REPOSITORY_ID']}/{os.environ['GITHUB_RUN_ID']}/{os.environ['GITHUB_RUN_ATTEMPT']}/{mode}.tfplan"
        # Encrypted S3 storage, never GitHub artifacts or public plan logs.
        run("aws", "s3api", "put-object", "--bucket", BUCKET, "--key", key,
            "--body", str(path), "--server-side-encryption", "aws:kms", "--ssekms-key-id", key_arn)
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            output.write(f"key={key}\nhash={hashlib.sha256(path.read_bytes()).hexdigest()}\ncommit={os.environ['GITHUB_SHA']}\nexpires={int(time.time()) + 7200}\n")
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
            summary.write(f"### Reviewed {mode} plan\n\nCommit: {os.environ['GITHUB_SHA']}\n\n")
            summary.write("| Resource | Actions |\n| --- | --- |\n")
            for address, actions in rows:
                summary.write(f"| `{address}` | {', '.join(actions)} |\n")
            if not rows:
                summary.write("| No resource changes | none |\n")
            summary.write("\nOnly addresses/actions are shown. Review the raw plan privately if configuration details need inspection. Approval expires after two hours.\n")
        path.unlink()
    elif operation == "apply":
        expected = os.environ
        if expected["PLAN_COMMIT"] != expected["GITHUB_SHA"] or int(expected["PLAN_EXPIRES"]) < time.time():
            raise ValueError("Plan expired or belongs to another commit; generate a new plan")
        prefix = f"ci-plans/{expected['GITHUB_REPOSITORY_ID']}/{expected['GITHUB_RUN_ID']}/"
        if not expected["PLAN_KEY"].startswith(prefix) or not expected["PLAN_KEY"].endswith(f"/{value}.tfplan"):
            raise ValueError("Plan key belongs to another run or operation")
        run("aws", "s3api", "get-object", "--bucket", BUCKET, "--key", expected["PLAN_KEY"], str(path))
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected["PLAN_HASH"]:
            raise ValueError("Saved-plan checksum mismatch")
        # Recheck the downloaded plan; apply never silently generates another plan.
        review(json.loads(run("terraform", "-chdir=infra", "show", "-json", str(path))), value)
        run("terraform", "-chdir=infra", "apply", "-input=false", "-no-color", "-lock-timeout=60s", str(path))
        path.unlink()
        print("Approved saved plan applied successfully")
    else:
        raise ValueError("Unknown operation")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # Only controlled messages; unexpected SDK/HTTP exceptions remain private.
        print(str(error) if isinstance(error, (ValueError, RuntimeError)) else "CI operation failed; no private output displayed", file=sys.stderr)
        sys.exit(1)