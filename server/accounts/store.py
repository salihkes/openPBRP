"""The accounts table: one row per player, with what they keep between visits."""

import json
import sqlite3
import time

RESERVED_NAMES = frozenset((
    "admin", "administrator", "builder", "console", "everyone", "mod", "moderator", "observer",
    "official", "owner", "root", "server", "staff", "support", "system",
))


class Accounts:
    """`world` names the server whose looks and positions these are; the main one's is empty."""

    def __init__(self, db, clock=time.time, world=""):
        self.world = world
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
        account = self.db.execute("SELECT * FROM accounts WHERE id = ?", (account_id,)).fetchone()
        if account is None or not self.world:
            return account
        return {**dict(account), **self._profile(account_id)}

    def _profile(self, account_id):
        """The look and position kept for this world; both are None before the first visit."""
        profile = self.db.execute(
            "SELECT look, position FROM world_profiles WHERE world = ? AND account_id = ?",
            (self.world, account_id),
        ).fetchone()
        return dict(profile) if profile else {"look": None, "position": None}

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
        self._save_profile(account_id, "look", look)

    def save_position(self, account_id, position, yaw):
        self._save_profile(account_id, "position", [*position, yaw])

    def _save_profile(self, account_id, column, value):
        text = json.dumps(value)
        if not self.world:
            self._write(f"UPDATE accounts SET {column} = ? WHERE id = ?", (text, account_id))
            return
        self._write(
            f"INSERT INTO world_profiles (world, account_id, {column}) VALUES (?, ?, ?) "
            f"ON CONFLICT (world, account_id) DO UPDATE SET {column} = excluded.{column}",
            (self.world, account_id, text),
        )

    def _write(self, statement, values):
        with self.db:
            self.db.execute(statement, values)
