"""One-off initialization of a fresh ECSv1 RDS database; never run by the API."""

import argparse
import os
import re
import sys
from pathlib import Path

from psycopg import sql

from canopy.postgres import connect

CA_BUNDLE = Path(__file__).parent / "certs" / "eu-west-2-bundle.pem"


def initialize(db, reader_password, writer_password):
    """Create fresh application objects atomically; refuse pre-existing objects."""
    if any(not 24 <= len(value) <= 128 for value in (reader_password, writer_password)):
        raise ValueError("Application passwords must contain 24 to 128 characters")
    if reader_password == writer_password:
        raise ValueError("Application passwords must differ")
    with db.transaction():
        db.execute("SELECT pg_advisory_xact_lock(hashtextextended('canopyops-ecsv1-bootstrap', 0))")
        if db.execute("SELECT 1 FROM pg_namespace WHERE nspname = 'canopy'").fetchone():
            raise RuntimeError("Application schema already exists; refusing to initialize again")
        if db.execute(
            "SELECT 1 FROM pg_roles WHERE rolname IN ('canopy_reader', 'canopy_writer')"
        ).fetchone():
            raise RuntimeError("Application roles already exist; refusing to change them")
        for role, password in (("canopy_reader", reader_password), ("canopy_writer", writer_password)):
            # SQL receives a SCRAM verifier, never the plaintext application password.
            verifier = db.pgconn.encrypt_password(
                password.encode(), role.encode(), algorithm=b"scram-sha-256"
            ).decode()
            db.execute(sql.SQL(
                "CREATE ROLE {} LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE "
                "NOINHERIT NOREPLICATION NOBYPASSRLS PASSWORD {}"
            ).format(sql.Identifier(role), sql.Literal(verifier)))
        db.execute("CREATE SCHEMA canopy")
        db.execute("""CREATE TABLE canopy.events (
            id text PRIMARY KEY,
            station text NOT NULL,
            observed text NOT NULL,
            observed_at timestamptz NOT NULL,
            payload text NOT NULL
        )""")
        db.execute("CREATE INDEX events_station_time ON canopy.events (station, observed_at DESC, id DESC)")
        db.execute("CREATE TABLE canopy.states (id text PRIMARY KEY, payload text NOT NULL)")
        db.execute("REVOKE ALL ON DATABASE canopy FROM PUBLIC")
        db.execute("REVOKE CREATE ON SCHEMA public FROM PUBLIC")
        db.execute("REVOKE ALL ON SCHEMA canopy FROM PUBLIC")
        db.execute("REVOKE ALL ON ALL TABLES IN SCHEMA canopy FROM PUBLIC")
        db.execute("GRANT CONNECT ON DATABASE canopy TO canopy_reader, canopy_writer")
        db.execute("GRANT USAGE ON SCHEMA canopy TO canopy_reader, canopy_writer")
        db.execute("GRANT SELECT ON canopy.events, canopy.states TO canopy_reader")
        db.execute("GRANT SELECT, INSERT ON canopy.events TO canopy_writer")
        db.execute("GRANT SELECT, INSERT, UPDATE ON canopy.states TO canopy_writer")


def cloud_settings(settings):
    """Reject local databases, other RDS instances and unverified TLS."""
    if not re.fullmatch(
        r"canopyops-ecsv1-postgres\.[a-z0-9-]+\.eu-west-2\.rds\.amazonaws\.com",
        settings.get("PGHOST", ""),
    ):
        raise ValueError("Expected the London ECSv1 RDS endpoint")
    expected = {"PGDATABASE": "canopy", "PGUSER": "postgres", "PGSSLMODE": "verify-full"}
    if any(settings.get(key) != value for key, value in expected.items()):
        raise ValueError("Unexpected database, administrator or TLS mode")
    if settings.get("PGPORT", "5432") != "5432":
        raise ValueError("Unexpected database port")
    if settings.get("PGPASSWORD_FILE") or not settings.get("PGPASSWORD"):
        raise ValueError("Inject the administrator password from Secrets Manager")
    if settings.get("PGSSLROOTCERT") != str(CA_BUNDLE) or not CA_BUNDLE.is_file():
        raise ValueError("Expected the bundled public RDS CA certificates")
    return settings["CANOPY_READER_PASSWORD"], settings["CANOPY_WRITER_PASSWORD"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--initialize", action="store_true", required=True)
    parser.parse_args()
    try:
        reader_password, writer_password = cloud_settings(os.environ)
        with connect() as db:
            if not db.execute(
                "SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid()"
            ).fetchone()[0]:
                raise RuntimeError("TLS is required")
            initialize(db, reader_password, writer_password)
    except Exception as error:
        # Do not send SQL, passwords, connection details or raw exceptions to logs.
        print("Database initialization failed (" + type(error).__name__ + "); no success recorded", file=sys.stderr)
        raise SystemExit(1) from None
    print("Fresh canopy schema and restricted reader/writer roles initialized successfully")


if __name__ == "__main__":
    main()
