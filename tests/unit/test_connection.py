"""Inspect mocked driver options without connecting or reading private files."""
import unittest
from unittest.mock import patch

from canopy.postgres import connect


class ConnectionTests(unittest.TestCase):
    def test_rds_requires_verified_tls(self):
        settings = {"PGHOST": "fixture.eu-west-2.rds.amazonaws.com", "PGUSER": "canopy_reader"}
        with patch.dict("os.environ", settings, clear=True), patch("psycopg.connect") as driver:
            connect()
            self.assertEqual(driver.call_args.kwargs["sslmode"], "verify-full")
            self.assertTrue(driver.call_args.kwargs["sslrootcert"].endswith("eu-west-2-bundle.pem"))
            self.assertNotIn("password", driver.call_args.kwargs)

    def test_rds_refuses_weaker_tls_before_connecting(self):
        for mode in ["disable", "allow", "prefer", "require", "verify-ca"]:
            with self.subTest(mode=mode), patch.dict("os.environ", {
                "PGHOST": "fixture.eu-west-2.rds.amazonaws.com", "PGUSER": "canopy_reader",
                "PGSSLMODE": mode,
            }, clear=True), patch("psycopg.connect") as driver:
                with self.assertRaises(ValueError):
                    connect()
                driver.assert_not_called()

    def test_local_connection_does_not_force_rds_certificate(self):
        with patch.dict("os.environ", {"PGHOST": "postgres", "PGUSER": "canopy_reader"}, clear=True):
            with patch("psycopg.connect") as driver:
                connect()
                self.assertNotIn("sslrootcert", driver.call_args.kwargs)
                self.assertNotIn("sslmode", driver.call_args.kwargs)