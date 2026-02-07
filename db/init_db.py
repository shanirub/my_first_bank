"""
Database Initialization Script

DB2 Equivalent: DDL execution, BIND PLAN
Mainframe: JCL job to run IKJEFT01 with SPUFI input
"""

from pathlib import Path

from .connection import get_cursor


SCHEMA_FILE = Path(__file__).parent / "schema.sql"


def init_database(drop_existing: bool = False) -> None:
    """
    Initialize the database schema.

    Args:
        drop_existing: If True, drop existing tables first (DESTRUCTIVE!)
    """
    if drop_existing:
        drop_tables()

    schema_sql = SCHEMA_FILE.read_text()

    with get_cursor(autocommit=True) as cur:
        cur.execute(schema_sql)

    print("Schema initialized successfully.")


def drop_tables() -> None:
    """
    Drop all tables. Use with caution!

    DB2 equivalent: DROP TABLE statements
    """
    tables = ["transaction_log", "transactions", "accounts"]

    with get_cursor(autocommit=True) as cur:
        for table in tables:
            cur.execute(f"DROP TABLE IF EXISTS {table} CASCADE")
            print(f"Dropped table: {table}")


def reset_database() -> None:
    """
    Drop and recreate all tables.
    Useful for development/testing.
    """
    init_database(drop_existing=True)


if __name__ == "__main__":
    import sys

    if len(sys.argv) > 1 and sys.argv[1] == "--reset":
        print("Resetting database (dropping all tables)...")
        reset_database()
    else:
        print("Initializing database...")
        init_database()
