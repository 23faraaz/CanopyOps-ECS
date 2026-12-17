
"""Synthetic plan-policy tests; no Terraform state, secrets or AWS calls."""

import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "terraform_plan",
    Path(__file__).resolve().parents[2] / "scripts/ci/terraform_plan.py",
)
ci = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ci)


def plan(address, kind, actions, before=None, after=None):
    return {
        "resource_changes": [
            {
                "address": address,
                "type": kind,
                "change": {
                    "actions": actions,
                    "before": before or {},
                    "after": after or {},
                },
            }
        ]
    }


class ReviewTests(unittest.TestCase):

    def test_foundation_cannot_hide_inside_application_module(self):
        for address, kind, before in [
            ("module.ecs.aws_iam_role.terraform_ci", "aws_iam_role", {}),
            ("module.alb.aws_s3_bucket.access_logs[0]", "aws_s3_bucket", {"bucket": ci.BUCKET, "force_destroy": True}),
            ("module.ecs.aws_iam_role.task", "aws_iam_role", {"name": "canopyops-ecsv1-terraform-destroy"}),
        ]:
            with self.subTest(address=address), self.assertRaises(ValueError):
                ci.review(plan(address, kind, ["delete"], before), "destroy")

    def test_prepare_rejects_unknown_values(self):
        fixture = plan("module.ecs.aws_ecs_service.api", "aws_ecs_service", ["update"], {"desired_count": 1}, {"desired_count": 0})
        fixture["resource_changes"][0]["change"]["after_unknown"] = {"task_definition": True}
        with self.assertRaises(ValueError):
            ci.review(fixture, "prepare")

    def test_prepare_snapshot_and_resource_specific_fields(self):
        before = {"deletion_protection": True, "skip_final_snapshot": False, "final_snapshot_identifier": "old"}
        after = {**before, "deletion_protection": False, "final_snapshot_identifier": "canopyops-ecsv1-final-123-1"}
        self.assertEqual(len(ci.review(plan("module.database.aws_db_instance.this", "aws_db_instance", ["update"], before, after), "prepare")), 1)
        for field, value in [("skip_final_snapshot", True), ("deletion_protection", True), ("final_snapshot_identifier", "")]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                ci.review(plan("module.database.aws_db_instance.this", "aws_db_instance", ["update"], before, {**after, field: value}), "prepare")

    def test_destroy_rejects_active_service(self):
        with self.assertRaises(ValueError):
            ci.review(plan("module.ecs.aws_ecs_service.api", "aws_ecs_service", ["delete"], {"desired_count": 1}), "destroy")

    def test_deploy_rejects_database_replacement(self):
        with self.assertRaises(ValueError):
            ci.review(
                plan(
                    "module.database.aws_db_instance.this",
                    "aws_db_instance",
                    ["delete", "create"],
                ),
                "deploy",
            )

    def test_new_task_revision_allowed(self):
        self.assertEqual(
            len(
                ci.review(
                    plan(
                        'module.ecs.aws_ecs_task_definition.this["api"]',
                        "aws_ecs_task_definition",
                        ["delete", "create"],
                    ),
                    "deploy",
                )
            ),
            1,
        )

    def test_foundation_resources_rejected(self):
        for address in [
            "module.ecr.aws_ecr_repository.this",
            "aws_s3_bucket.state",
            "module.github.aws_iam_role.this",
        ]:
            with self.subTest(address=address), self.assertRaises(ValueError):
                ci.review(
                    plan(address, "aws_s3_bucket", ["delete"]),
                    "destroy",
                )

    def test_destroy_rejects_mixed_changes(self):
        with self.assertRaises(ValueError):
            ci.review(
                plan(
                    "module.ecs.aws_ecs_service.api",
                    "aws_ecs_service",
                    ["update"],
                ),
                "destroy",
            )

    def test_destroy_requires_snapshot(self):
        for before in [
            {"deletion_protection": True},
            {"skip_final_snapshot": True},
            {},
        ]:
            with self.subTest(before=before), self.assertRaises(ValueError):
                ci.review(
                    plan(
                        "module.database.aws_db_instance.this",
                        "aws_db_instance",
                        ["delete"],
                        before,
                    ),
                    "destroy",
                )

        self.assertEqual(
            len(
                ci.review(
                    plan(
                        "module.database.aws_db_instance.this",
                        "aws_db_instance",
                        ["delete"],
                        {
                            "deletion_protection": False,
                            "skip_final_snapshot": False,
                            "final_snapshot_identifier": "fixture-final",
                        },
                    ),
                    "destroy",
                )
            ),
            1,
        )

    def test_destroy_requires_log_consent(self):
        with self.assertRaises(ValueError):
            ci.review(
                plan(
                    "module.alb.aws_s3_bucket.access_logs[0]",
                    "aws_s3_bucket",
                    ["delete"],
                    {"force_destroy": False},
                ),
                "destroy",
            )

    def test_prepare_rejects_unrelated_database_changes(self):
        with self.assertRaises(ValueError):
            ci.review(
                plan(
                    "module.database.aws_db_instance.this",
                    "aws_db_instance",
                    ["update"],
                    {"instance_class": "small"},
                    {"instance_class": "large"},
                ),
                "prepare",
            )

    def test_prepare_allows_only_stopping_service(self):
        address = "module.ecs.aws_ecs_service.api"

        self.assertEqual(
            len(
                ci.review(
                    plan(
                        address,
                        "aws_ecs_service",
                        ["update"],
                        {"desired_count": 1},
                        {"desired_count": 0},
                    ),
                    "prepare",
                )
            ),
            1,
        )

        with self.assertRaises(ValueError):
            ci.review(
                plan(
                    address,
                    "aws_ecs_service",
                    ["update"],
                    {"desired_count": 0},
                    {"desired_count": 1},
                ),
                "prepare",
            )

    def test_apply_rejects_changed_commit_before_aws(self):
        with patch.dict(
            "os.environ",
            {
                "RUNNER_TEMP": "/tmp",
                "PLAN_COMMIT": "old",
                "GITHUB_SHA": "new",
            },
            clear=True,
        ):
            with (
                patch(
                    "sys.argv",
                    ["terraform_plan.py", "apply", "deploy"],
                ),
                patch.object(ci, "run") as command,
            ):
                with self.assertRaises(ValueError):
                    ci.main()

                command.assert_not_called()

    def test_apply_rejects_expired_plan_before_aws(self):
        with patch.dict(
            "os.environ",
            {
                "RUNNER_TEMP": "/tmp",
                "PLAN_COMMIT": "same",
                "GITHUB_SHA": "same",
                "PLAN_EXPIRES": "0",
            },
            clear=True,
        ):
            with (
                patch(
                    "sys.argv",
                    ["terraform_plan.py", "apply", "deploy"],
                ),
                patch.object(ci, "run") as command,
            ):
                with self.assertRaises(ValueError):
                    ci.main()

                command.assert_not_called()

    def test_plan_requires_expected_account_kms_key_before_aws(self):
        for key in [
            "",
            "arn:aws:kms:eu-west-2:999999999999:key/00000000-0000-0000-0000-000000000000",
        ]:
            with (
                self.subTest(key=key),
                patch.dict(
                    "os.environ",
                    {
                        "RUNNER_TEMP": "/tmp",
                        "TF_STATE_KMS_KEY_ARN": key,
                    },
                    clear=True,
                ),
                patch(
                    "sys.argv",
                    ["terraform_plan.py", "plan", "deploy"],
                ),
                patch.object(ci, "run") as command,
            ):
                with self.assertRaises(ValueError):
                    ci.main()

                command.assert_not_called()

    def test_saved_plan_upload_uses_the_configured_cmk(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)

            (path / "application.tfplan").write_bytes(
                b"synthetic plan fixture"
            )

            key = (
                "arn:aws:kms:eu-west-2:667819981432:"
                "key/00000000-0000-0000-0000-000000000000"
            )

            settings = {
                "RUNNER_TEMP": folder,
                "TF_STATE_KMS_KEY_ARN": key,
                "GITHUB_REPOSITORY_ID": "fixture",
                "GITHUB_RUN_ID": "1",
                "GITHUB_RUN_ATTEMPT": "1",
                "GITHUB_SHA": "synthetic",
                "GITHUB_OUTPUT": str(path / "outputs"),
                "GITHUB_STEP_SUMMARY": str(path / "summary"),
            }

            with (
                patch.dict("os.environ", settings, clear=True),
                patch(
                    "sys.argv",
                    ["terraform_plan.py", "plan", "deploy"],
                ),
                patch.object(
                    ci,
                    "run",
                    side_effect=[
                        b"",
                        b'{"resource_changes":[]}',
                        b"{}",
                    ],
                ) as command,
            ):
                ci.main()

                upload = command.call_args_list[-1].args

                self.assertEqual(
                    upload[
                        upload.index("--server-side-encryption") + 1
                    ],
                    "aws:kms",
                )

                self.assertEqual(
                    upload[upload.index("--ssekms-key-id") + 1],
                    key,
                )

                self.assertNotIn("AES256", upload)

                self.assertFalse(
                    (path / "application.tfplan").exists()
                )

    # Regression tests for sanitized operation diagnostics.

    def test_run_reports_terraform_operation(self):
        with patch.object(ci.subprocess, "run") as process:
            process.return_value.returncode = 1
            process.return_value.stderr = b"private diagnostic"

            with self.assertRaises(RuntimeError) as error:
                ci.run("terraform", "-chdir=infra", "plan")

            self.assertIn(
                "terraform plan failed",
                str(error.exception),
            )

            self.assertNotIn(
                "private diagnostic",
                str(error.exception),
            )

    def test_run_reports_aws_operation(self):
        with patch.object(ci.subprocess, "run") as process:
            process.return_value.returncode = 1
            process.return_value.stderr = b"private diagnostic"

            with self.assertRaises(RuntimeError) as error:
                ci.run("aws", "s3api", "put-object")

            self.assertIn(
                "aws s3api put-object failed",
                str(error.exception),
            )

            self.assertNotIn(
                "private diagnostic",
                str(error.exception),
            )


if __name__ == "__main__":
    unittest.main()
