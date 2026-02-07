"""
Database Connection Management

DB2 Equivalent: Connection pooling, CONNECT statement
COBOL: EXEC SQL CONNECT TO :DB-NAME END-EXEC
"""

import os
from contextlib import contextmanager
from dataclasses import dataclass

import psycopg2
from psycopg2.extensions import connection, cursor
from dotenv import load_dotenv

load_dotenv()


# Using @dataclass instead of a regular class because DatabaseConfig is just
# a data container - no complex behavior. The decorator auto-generates
# __init__, __repr__, and __eq__ from the field definitions, so we skip
# the boilerplate of writing them ourselves.
@dataclass
class DatabaseConfig:
    """
    Database configuration.
    COBOL equivalent: WORKING-STORAGE configuration copybook.
    """
    host: str = os.getenv("DB_HOST", "localhost")
    port: int = int(os.getenv("DB_PORT", "5432"))
    dbname: str = os.getenv("DB_NAME", "mainframe_bank")
    user: str = os.getenv("DB_USER", "bank")
    password: str = os.getenv("DB_PASSWORD", "bank")

    def to_dsn(self) -> dict:
        """
        Pack config into a dict for psycopg2.connect().

        DSN = Data Source Name: the standard term for the set of parameters
        needed to connect to a database. psycopg2.connect() accepts keyword
        args (host, port, dbname, ...) so we return a dict and unpack it
        with ** at the call site: psycopg2.connect(**config.to_dsn())
        """
        return {
            "host": self.host,
            "port": self.port,
            "dbname": self.dbname,
            "user": self.user,
            "password": self.password,
        }


# Default configuration (loaded once from environment)
_config = DatabaseConfig()


def get_connection(config: DatabaseConfig | None = None) -> connection:
    """
    Get a raw database connection. Caller manages its lifecycle.

    You rarely need this directly - prefer get_cursor() or
    get_transaction() which handle cleanup automatically.

    DB2 equivalent: CONNECT TO database
    COBOL: EXEC SQL CONNECT TO :WS-DB-NAME END-EXEC
    """
    cfg = config or _config
    return psycopg2.connect(**cfg.to_dsn())


@contextmanager
def get_cursor(
    config: DatabaseConfig | None = None,
    autocommit: bool = False,
):
    """
    Context manager that yields a cursor. Best for simple queries.

    The connection is managed behind the scenes: auto-committed on
    success, rolled back on exception, and always closed on exit.

    Use this as your default for reads and simple writes:
        with get_cursor() as cur:
            cur.execute("SELECT * FROM accounts WHERE account_number = %s", (acct,))
            row = cur.fetchone()
        # Connection committed and closed automatically

    DB2 equivalent: DECLARE CURSOR / OPEN CURSOR / CLOSE CURSOR

    Args:
        config: Optional database configuration override
        autocommit: If True, each statement commits immediately
                   (like DB2 autocommit mode). Used for DDL statements.
    """
    conn = get_connection(config)
    conn.autocommit = autocommit
    cur = conn.cursor()
    try:
        yield cur  # <-- caller gets just the cursor
        if not autocommit:
            conn.commit()  # EXEC SQL COMMIT WORK
    except Exception:
        if not autocommit:
            conn.rollback()  # EXEC SQL ROLLBACK WORK
        raise
    finally:
        cur.close()
        conn.close()


@contextmanager
def get_transaction(config: DatabaseConfig | None = None):
    """
    Context manager that yields (connection, cursor). Use when you need
    connection-level control that get_cursor() can't provide:

    - Savepoints (partial rollback within a transaction)
    - Passing the same connection to multiple functions
    - The CICSTransactionManager in step 1.2 will use this

    Example:
        with get_transaction() as (conn, cur):
            cur.execute("UPDATE accounts SET balance_cents = balance_cents - %s ...", ...)
            # Create a savepoint (partial rollback point)
            conn.cursor().execute("SAVEPOINT before_fee")
            cur.execute("INSERT INTO transactions ...")
        # Auto-commits on success, full rollback on exception

    DB2 equivalent: BEGIN TRANSACTION / COMMIT / ROLLBACK
    CICS equivalent: SYNCPOINT
    """
    conn = get_connection(config)
    conn.autocommit = False
    cur = conn.cursor()
    try:
        yield conn, cur  # <-- caller gets both
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        cur.close()
        conn.close()