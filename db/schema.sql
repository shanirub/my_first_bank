-- ============================================================================
-- MAINFRAME BANK SCHEMA
-- DB2 Equivalent: DDL for core banking tables
-- COBOL Copybook: Would define record layouts matching these columns
-- ============================================================================

-- ACCOUNTS table
-- DB2: Core account master file
-- COBOL: ACCT-MASTER-REC copybook
CREATE TABLE accounts (
    -- ACCT-NUMBER: PIC X(16) - Account identifier
    account_number  VARCHAR(16) PRIMARY KEY,

    -- ACCT-NAME: PIC X(50) - Account holder name
    account_name    VARCHAR(50) NOT NULL,

    -- ACCT-TYPE: PIC X(1) - C=Checking, S=Savings, L=Loan
    account_type    CHAR(1) NOT NULL CHECK (account_type IN ('C', 'S', 'L')),

    -- ACCT-STATUS: PIC X(1) - A=Active, F=Frozen, C=Closed
    -- COBOL 88-levels: 88 ACCT-ACTIVE VALUE 'A', 88 ACCT-FROZEN VALUE 'F'
    account_status  CHAR(1) NOT NULL DEFAULT 'A' CHECK (account_status IN ('A', 'F', 'C')),

    -- ACCT-BALANCE: PIC S9(13)V99 COMP-3 - Balance in cents (avoid float!)
    -- Stored as integer cents for precision (mainframe standard)
    balance_cents   BIGINT NOT NULL DEFAULT 0,

    -- ACCT-CURRENCY: PIC X(3) - ISO currency code
    currency_code   CHAR(3) NOT NULL DEFAULT 'USD',

    -- ACCT-OPEN-DATE: PIC X(10) - YYYY-MM-DD
    opened_date     DATE NOT NULL DEFAULT CURRENT_DATE,

    -- ACCT-LAST-TXN-DATE: For activity tracking
    last_txn_date   TIMESTAMP,

    -- DB2: Row versioning for optimistic locking
    version         INTEGER NOT NULL DEFAULT 1,

    -- Audit timestamps
    created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- TRANSACTIONS table
-- DB2: Transaction detail file
-- COBOL: TXN-DETAIL-REC copybook
CREATE TABLE transactions (
    -- TXN-ID: System-generated unique identifier
    txn_id          BIGSERIAL PRIMARY KEY,

    -- TXN-REF: PIC X(20) - External reference (idempotency key)
    txn_reference   VARCHAR(20) NOT NULL UNIQUE,

    -- TXN-TYPE: PIC X(4) - XFER, DPST, WDRL, FEE, INT, ADJ
    txn_type        VARCHAR(4) NOT NULL CHECK (txn_type IN ('XFER', 'DPST', 'WDRL', 'FEE', 'INT', 'ADJ')),

    -- Source and destination accounts (nullable for deposits/withdrawals)
    from_account    VARCHAR(16) REFERENCES accounts(account_number),
    to_account      VARCHAR(16) REFERENCES accounts(account_number),

    -- TXN-AMOUNT: PIC S9(13)V99 COMP-3 - Amount in cents
    amount_cents    BIGINT NOT NULL CHECK (amount_cents > 0),

    currency_code   CHAR(3) NOT NULL DEFAULT 'USD',

    -- TXN-STATUS: PIC X(1) - P=Pending, C=Complete, F=Failed, R=Reversed
    txn_status      CHAR(1) NOT NULL DEFAULT 'P' CHECK (txn_status IN ('P', 'C', 'F', 'R')),

    -- TXN-DESC: PIC X(50) - Transaction description
    description     VARCHAR(50),

    -- Timestamps - critical for mainframe reconciliation
    created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at    TIMESTAMP,

    -- Ensure at least one account is specified
    CONSTRAINT chk_accounts CHECK (from_account IS NOT NULL OR to_account IS NOT NULL)
);

-- TRANSACTION_LOG table
-- DB2: Audit trail / SMF-style logging
-- COBOL: Used for EOD reconciliation and audit
CREATE TABLE transaction_log (
    -- LOG-ID: Sequential log entry
    log_id          BIGSERIAL PRIMARY KEY,

    -- Reference to transaction (nullable for system events)
    txn_id          BIGINT REFERENCES transactions(txn_id),

    -- LOG-ACTION: What happened
    action          VARCHAR(20) NOT NULL,

    -- LOG-ACCT: Account affected
    account_number  VARCHAR(16) REFERENCES accounts(account_number),

    -- Balance snapshot BEFORE and AFTER (for reconciliation)
    -- COBOL: WS-PREV-BAL, WS-NEW-BAL
    prev_balance_cents  BIGINT,
    new_balance_cents   BIGINT,

    -- LOG-MSG: Additional context
    message         VARCHAR(200),

    -- CICS-like metadata
    terminal_id     VARCHAR(8),   -- CICS TERMID equivalent
    operator_id     VARCHAR(8),   -- CICS USERID equivalent
    program_name    VARCHAR(8),   -- CICS PROGRAM equivalent

    -- Timestamp with microsecond precision for ordering
    logged_at       TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Indexes for common query patterns
CREATE INDEX idx_txn_from_account ON transactions(from_account);
CREATE INDEX idx_txn_to_account ON transactions(to_account);
CREATE INDEX idx_txn_status ON transactions(txn_status);
CREATE INDEX idx_txn_created ON transactions(created_at);
CREATE INDEX idx_log_txn_id ON transaction_log(txn_id);
CREATE INDEX idx_log_account ON transaction_log(account_number);
CREATE INDEX idx_log_timestamp ON transaction_log(logged_at);

-- ============================================================================
-- Comments for mainframe developers:
--
-- COBOL PIC CLAUSE MAPPINGS:
--   VARCHAR(n)  -> PIC X(n)
--   CHAR(n)     -> PIC X(n) (fixed length)
--   BIGINT      -> PIC S9(18) COMP or COMP-3
--   INTEGER     -> PIC S9(9) COMP
--   TIMESTAMP   -> PIC X(26) or formatted date fields
--
-- DB2 CONCEPTS:
--   SELECT FOR UPDATE -> Row-level locking (COBOL: WITH HOLD cursor)
--   BIGSERIAL        -> Identity column (DB2: GENERATED ALWAYS AS IDENTITY)
--   REFERENCES       -> Referential integrity (DB2: FOREIGN KEY)
-- ============================================================================