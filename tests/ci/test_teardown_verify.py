"""Synthetic teardown checks: no AWS credentials, network or real state."""
import importlib.util
import json
import os
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("teardown_verify", Path(__file__).resolve().parents[2] / "scripts/ci/teardown_verify.py")
verify = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verify)


class VerificationTests(unittest.TestCase):
    def test_access_denied_is_not_absence_and_output_stays_private(self):
        with patch.object(verify.subprocess, "run", return_value=SimpleNamespace(returncode=1, stderr=b"(AccessDenied) private-details")):
            with self.assertRaises(RuntimeError) as caught:
                verify.aws("iam", "get-role", missing="NoSuchEntity")
            self.assertNotIn("private-details", str(caught.exception))

    def test_exact_not_found_is_accepted(self):
        with patch.object(verify.subprocess, "run", return_value=SimpleNamespace(returncode=254, stderr=b"An error occurred (NoSuchEntity)")):
            self.assertIsNone(verify.aws("iam", "get-role", missing="NoSuchEntity"))

    def test_standalone_writer_blocks_teardown(self):
        with patch.object(verify, "aws", return_value={"taskArns": ["synthetic-task"]}):
            with self.assertRaises(ValueError):
                verify.prepared()

    def test_no_tasks_is_required_for_running_and_pending_queries(self):
        with patch.object(verify, "aws", return_value={"taskArns": []}) as query:
            verify.prepared()
            self.assertEqual(query.call_count, 2)

    def test_nonempty_state_blocks_success(self):
        state = {"values": {"root_module": {"child_modules": [{"resources": [{"mode": "managed"}]}]}}}
        with patch.object(verify.subprocess, "run", return_value=SimpleNamespace(returncode=0, stdout=json.dumps(state).encode())):
            with self.assertRaises(ValueError):
                verify.removed({})

    def test_missing_or_unavailable_final_snapshot_blocks_success(self):
        change = {"type": "aws_db_instance", "change": {"actions": ["delete"], "before": {"identifier": "synthetic-db", "final_snapshot_identifier": "synthetic-final"}}}
        for snapshot in [[], [{"Status": "creating"}]]:
            with self.subTest(snapshot=snapshot), patch.object(verify.subprocess, "run", return_value=SimpleNamespace(returncode=0, stdout=b'{}')), patch.object(verify, "aws", side_effect=[None, {"DBSnapshots": snapshot}]):
                with self.assertRaises(ValueError):
                    verify.removed({"resource_changes": [change]})

    def test_valid_encrypted_final_snapshot_is_accepted(self):
        change = {"type": "aws_db_instance", "change": {"actions": ["delete"], "before": {"identifier": "synthetic-db", "final_snapshot_identifier": "synthetic-final"}}}
        snapshot = {"Status": "available", "Encrypted": True, "SnapshotType": "manual", "DBInstanceIdentifier": "synthetic-db"}
        with patch.object(verify.subprocess, "run", return_value=SimpleNamespace(returncode=0, stdout=b'{}')), patch.object(verify, "aws", side_effect=[None, {"DBSnapshots": [snapshot]}]):
            verify.removed({"resource_changes": [change]})

    def test_disabled_foundation_key_blocks_apply(self):
        answers = [
            {"Status": "Enabled"},
            {"ServerSideEncryptionConfiguration": {"Rules": [{"ApplyServerSideEncryptionByDefault": {"SSEAlgorithm": "aws:kms", "KMSMasterKeyID": "synthetic-key"}}]}},
            {"PublicAccessBlockConfiguration": dict.fromkeys(["BlockPublicAcls", "IgnorePublicAcls", "BlockPublicPolicy", "RestrictPublicBuckets"], True)},
            {"KeyMetadata": {"KeyState": "PendingDeletion"}},
        ]
        with patch.dict(os.environ, {"TF_STATE_KMS_KEY_ARN": "synthetic-key"}), patch.object(verify, "aws", side_effect=answers):
            with self.assertRaises(ValueError):
                verify.foundations()
