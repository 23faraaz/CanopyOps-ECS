"""Integration checks against a disposable, isolated PostgreSQL database only."""
import os
import secrets
import ssl
import unittest
import uuid
from datetime import datetime, timezone
from unittest.mock import patch

import psycopg
from canopy.bootstrap import CA_BUNDLE, cloud_settings, initialize
from canopy.domain import Reading, STATIONS
from canopy.postgres import PostgresStore


class BootstrapTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.reader_password = secrets.token_urlsafe(32)
        cls.writer_password = secrets.token_urlsafe(32)
        with cls.connection('postgres') as db:
            initialize(db, cls.reader_password, cls.writer_password)

    @classmethod
    def connection(cls, user):
        password = {'canopy_reader': cls.reader_password,
                    'canopy_writer': cls.writer_password}.get(user)
        return psycopg.connect(host='bootstrap-postgres', dbname='canopy', user=user,
                               password=password, connect_timeout=5)

    def test_certificate_and_runtime(self):
        self.assertEqual(os.getuid(), 10001)
        self.assertGreaterEqual(len(ssl.create_default_context(cafile=str(CA_BUNDLE)).get_ca_certs()), 1)

    def test_cloud_guard(self):
        settings = {'PGHOST': 'canopyops-ecsv1-postgres.example.eu-west-2.rds.amazonaws.com',
                    'PGDATABASE': 'canopy', 'PGUSER': 'postgres', 'PGSSLMODE': 'verify-full',
                    'PGPASSWORD': secrets.token_urlsafe(32), 'PGSSLROOTCERT': str(CA_BUNDLE),
                    'CANOPY_READER_PASSWORD': self.reader_password,
                    'CANOPY_WRITER_PASSWORD': self.writer_password}
        self.assertEqual(cloud_settings(settings), (self.reader_password, self.writer_password))
        for key, value in [('PGHOST', 'postgres'), ('PGSSLMODE', 'require'),
                           ('PGDATABASE', 'other'), ('PGUSER', 'canopy_reader'),
                           ('PGSSLROOTCERT', '/tmp/missing.pem')]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                cloud_settings({**settings, key: value})

    def test_rds_connection_requires_verified_tls(self):
        from canopy.postgres import connect
        settings = {'PGHOST': 'canopyops-ecsv1-postgres.example.eu-west-2.rds.amazonaws.com',
                    'PGUSER': 'canopy_reader', 'PGDATABASE': 'canopy'}
        with patch.dict(os.environ, settings, clear=True), patch('psycopg.connect') as driver:
            connect()
            self.assertEqual(driver.call_args.kwargs['sslmode'], 'verify-full')
            self.assertEqual(driver.call_args.kwargs['sslrootcert'], str(CA_BUNDLE))
        with patch.dict(os.environ, {**settings, 'PGSSLMODE': 'disable'}, clear=True):
            with self.assertRaises(ValueError):
                connect()

    def test_local_connection_settings_preserved(self):
        from canopy.postgres import connect
        with patch.dict(os.environ, {'PGHOST': 'postgres', 'PGUSER': 'canopy_reader'}, clear=True), patch('psycopg.connect') as driver:
            connect()
            self.assertNotIn('sslmode', driver.call_args.kwargs)
            self.assertNotIn('sslrootcert', driver.call_args.kwargs)

    def test_reader_cannot_write(self):
        with self.connection('canopy_reader') as db:
            self.assertIsInstance(db.execute('SELECT count(*) FROM canopy.states').fetchone()[0], int)
            with self.assertRaises(psycopg.errors.InsufficientPrivilege):
                db.execute("INSERT INTO canopy.states VALUES ('unauthorized', '{}')")

    def test_role_privileges(self):
        with self.connection('postgres') as db:
            rows=db.execute("SELECT rolsuper, rolcreatedb, rolcreaterole, rolreplication, rolbypassrls "
                            "FROM pg_roles WHERE rolname IN ('canopy_reader','canopy_writer')").fetchall()
            self.assertEqual(len(rows), 2)
            self.assertTrue(all(not any(row) for row in rows))
        for statement in ['DELETE FROM canopy.events', 'CREATE TABLE canopy.unauthorized (id int)']:
            with self.connection('canopy_writer') as db:
                with self.assertRaises(psycopg.errors.InsufficientPrivilege):
                    db.execute(statement)

    def test_writer_round_trip_and_duplicate(self):
        reading=Reading(event_id=str(uuid.uuid4()), station_id=next(iter(STATIONS)),
                        observed_at=datetime.now(timezone.utc), temperature=20,
                        humidity=60, soil_moisture=40)
        with patch('canopy.postgres.connect', side_effect=lambda: self.connection('canopy_writer')):
            store=PostgresStore()
            self.assertTrue(store.process(reading))
            self.assertFalse(store.process(reading))
        with patch('canopy.postgres.connect', side_effect=lambda: self.connection('canopy_reader')):
            store=PostgresStore()
            self.assertIn(reading.station_id, store.states())
            self.assertEqual(len(store.history(reading.station_id)), 1)

    def test_rerun_refuses_without_changes(self):
        with self.connection('postgres') as db:
            before=db.execute('SELECT count(*) FROM canopy.events').fetchone()
            with self.assertRaises(RuntimeError):
                initialize(db, self.reader_password, self.writer_password)
            after=db.execute('SELECT count(*) FROM canopy.events').fetchone()
            self.assertEqual(before, after)


if __name__ == '__main__':
    unittest.main()
