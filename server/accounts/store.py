"""The accounts table: one row per player, with what they keep between visits."""

import json
import sqlite3
import time

RESERVED_NAMES = frozenset((
    "admin", "administrator", "builder", "console", "everyone", "mod", "moderator", "observer",
    "official", "owner", "root", "server", "staff", "support", "system",
))


class Accounts:
    def __init__(self, db, clock=time.time):
        self.db = db
        self.clock = clock

    def create(self, name, password_hash):
        """The new account's id, or None when the name is taken."""
        try:
            with self.db:
                cursor = self.db.execute(
                    "INSERT INTO accounts (name, password_hash, created) VALUES (?, ?, ?)",
                    (name, password_hash, self.clock()),
                )
        except sqlite3.IntegrityError:
            return None
        return cursor.lastrowid

    def by_name(self, name):
        return self.db.execute("SELECT * FROM accounts WHERE name = ?", (name,)).fetchone()

    def by_id(self, account_id):
        return self.db.execute("SELECT * FROM accounts WHERE id = ?", (account_id,)).fetchone()

    def everyone(self):
        return self.db.execute("SELECT * FROM accounts ORDER BY id").fetchall()

    def set_password(self, account_id, password_hash):
        values = (password_hash, account_id)
        self._write("UPDATE accounts SET password_hash = ? WHERE id = ?", values)

    def set_role(self, account_id, role):
        self._write("UPDATE accounts SET role = ? WHERE id = ?", (role, account_id))

    def set_last_ip(self, account_id, ip):
        self._write("UPDATE accounts SET last_ip = ? WHERE id = ?", (ip, account_id))

    def set_muted_until(self, account_id, until):
        self._write("UPDATE accounts SET muted_until = ? WHERE id = ?", (until, account_id))

    def save_look(self, account_id, look):
        self._write("UPDATE accounts SET look = ? WHERE id = ?", (json.dumps(look), account_id))

    def save_position(self, account_id, position, yaw):
        spot = json.dumps([*position, yaw])
        self._write("UPDATE accounts SET position = ? WHERE id = ?", (spot, account_id))

    def _write(self, statement, values):
        with self.db:
            self.db.execute(statement, values)
