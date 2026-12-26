"""The parts on disk: one SQLite file, written before any change is told to players."""

import json
import sqlite3

from . import rules

FILE = "parts.sqlite3"
REVISION = "revision"
SCHEMA = """
CREATE TABLE IF NOT EXISTS parts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    owner TEXT NOT NULL,
    body TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS parts_owner ON parts (owner);
CREATE TABLE IF NOT EXISTS counters (name TEXT PRIMARY KEY, value INTEGER NOT NULL);
"""


class Store:
    """Every part by id, kept in memory and written through to the file."""

    def __init__(self, folder, radius, log):
        self.db = sqlite3.connect(folder / FILE)
        self.db.execute("PRAGMA journal_mode = WAL")
        self.db.execute("PRAGMA synchronous = NORMAL")
        self.db.executescript(SCHEMA)
        self.parts = {}
        self.revision = self._counter(REVISION)
        self._load(radius, log)

    def close(self):
        self.db.close()

    def owned_by(self, owner):
        """The ids of an account's parts; names compare without regard to case."""
        wanted = owner.lower()
        return [key for key, part in self.parts.items() if part["owner"].lower() == wanted]

    def create(self, owner, described):
        """Saves new parts and returns them with their ids."""
        with self.db:
            made = [self._insert(owner, part) for part in described]
            self._advance()
        for part in made:
            self.parts[part["id"]] = part
        return made

    def _insert(self, owner, part):
        """Saves one new part inside the open transaction and returns it with its id."""
        cursor = self.db.execute(
            "INSERT INTO parts (owner, body) VALUES (?, ?)", (owner, _body(part))
        )
        if cursor.lastrowid > rules.LARGEST_ID:
            raise rules.Refused("This world has run out of part numbers.")
        return {"id": cursor.lastrowid, "owner": owner, **part}

    def change(self, items):
        """Overwrites the listed fields of each item's part; every id must exist."""
        changed = [{**self.parts[item["id"]], **item} for item in items]
        with self.db:
            self.db.executemany(
                "UPDATE parts SET body = ? WHERE id = ?",
                [(_body(part), part["id"]) for part in changed],
            )
            self._advance()
        for part in changed:
            self.parts[part["id"]] = part

    def delete(self, ids):
        with self.db:
            self.db.executemany("DELETE FROM parts WHERE id = ?", [(key,) for key in ids])
            self._advance()
        for key in ids:
            del self.parts[key]

    def wipe(self):
        with self.db:
            self.db.execute("DELETE FROM parts")
            self._advance()
        self.parts.clear()

    def _advance(self):
        """Counts one more change, inside the transaction that makes it."""
        self.db.execute(
            "INSERT INTO counters (name, value) VALUES (?, ?) "
            "ON CONFLICT (name) DO UPDATE SET value = excluded.value",
            (REVISION, self.revision + 1),
        )
        self.revision += 1

    def _counter(self, name):
        row = self.db.execute("SELECT value FROM counters WHERE name = ?", (name,)).fetchone()
        return row[0] if row else 0

    def _load(self, radius, log):
        """Reads every saved part; one that no longer passes the rules is left out and logged."""
        for key, owner, body in self.db.execute("SELECT id, owner, body FROM parts ORDER BY id"):
            try:
                part = rules.new_part(json.loads(body), radius)
            except (ValueError, TypeError, RecursionError) as problem:
                log.warning("part %s is unreadable and was left out: %s", key, problem)
                continue
            self.parts[key] = {"id": key, "owner": owner, **part}


def _body(part):
    """A part as saved: everything but its id and owner, which have their own columns."""
    kept = {key: value for key, value in part.items() if key not in ("id", "owner")}
    return json.dumps(kept, separators=(",", ":"))
