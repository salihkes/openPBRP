"""The SQLite file: opens it and brings its tables up to date."""

import sqlite3

FILE_NAME = "game.sqlite3"
BUSY_MILLISECONDS = 5000

# One script per schema version, in order; a new version is a new entry, never an edit.
MIGRATIONS = (
    """
    CREATE TABLE accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'player',
        created REAL NOT NULL,
        last_ip TEXT NOT NULL DEFAULT '',
        muted_until REAL NOT NULL DEFAULT 0,
        look TEXT,
        position TEXT
    );
    CREATE TABLE sessions (
        token_hash TEXT PRIMARY KEY,
        account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        expires REAL NOT NULL
    );
    CREATE INDEX sessions_by_account ON sessions(account_id);
    CREATE TABLE recovery_codes (
        account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        code_hash TEXT NOT NULL,
        PRIMARY KEY (account_id, code_hash)
    );
    CREATE TABLE bans (
        account_id INTEGER PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
        until REAL,
        reason TEXT NOT NULL,
        created REAL NOT NULL
    );
    CREATE TABLE ip_bans (
        ip TEXT PRIMARY KEY,
        until REAL,
        reason TEXT NOT NULL,
        created REAL NOT NULL
    );
    CREATE TABLE audit (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        at REAL NOT NULL,
        actor TEXT NOT NULL,
        action TEXT NOT NULL,
        target TEXT NOT NULL,
        detail TEXT NOT NULL
    );
    CREATE TABLE meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
    );
    """,
    """
    CREATE TABLE world_profiles (
        world TEXT NOT NULL,
        account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        look TEXT,
        position TEXT,
        PRIMARY KEY (world, account_id)
    );
    """,
)


def open_database(folder):
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / FILE_NAME
    path.touch(mode=0o600)
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("PRAGMA synchronous=NORMAL")
    db.execute("PRAGMA foreign_keys=ON")
    db.execute(f"PRAGMA busy_timeout={BUSY_MILLISECONDS}")
    _migrate(db)
    return db


def _migrate(db):
    version = db.execute("PRAGMA user_version").fetchone()[0]
    for number, script in enumerate(MIGRATIONS[version:], start=version + 1):
        db.executescript(f"BEGIN;{script}PRAGMA user_version={number};COMMIT;")
