"""Storage selection for the simplified local PostgreSQL application."""
from canopy.postgres import PostgresStore


def store():
    return PostgresStore()
