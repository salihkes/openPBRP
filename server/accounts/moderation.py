"""Bans by account and by address, and the audit log of who did what to whom."""

import time

SECONDS_PER_HOUR = 3600
CONSOLE = "console"


def until_after(hours, now):
    """When a ban of `hours` ends; None means it never does."""
    return None if hours is None else now + hours * SECONDS_PER_HOUR


def banned_for(reason):
    """What a banned player is told."""
    return f"Banned: {reason}" if reason else "Banned."


def ban_text(ban):
    """What the holder of a ban is told; `ban` is a row of the bans table or None."""
    return banned_for(ban["reason"] if ban is not None else "")


class Moderation:
    def __init__(self, db, clock=time.time):
        self.db = db
        self.clock = clock

    def ban(self, account_id, hours, reason):
        now = self.clock()
        with self.db:
            self.db.execute(
                "INSERT OR REPLACE INTO bans VALUES (?, ?, ?, ?)",
                (account_id, until_after(hours, now), reason, now),
            )
            self.db.execute("DELETE FROM sessions WHERE account_id = ?", (account_id,))

    def unban(self, account_id):
        with self.db:
            cursor = self.db.execute("DELETE FROM bans WHERE account_id = ?", (account_id,))
        return cursor.rowcount == 1

    def ban_of(self, account_id):
        """The account's ban while it lasts, else None."""
        return self.db.execute(
            "SELECT * FROM bans WHERE account_id = ? AND (until IS NULL OR until > ?)",
            (account_id, self.clock()),
        ).fetchone()

    def ban_ip(self, ip, hours, reason):
        now = self.clock()
        with self.db:
            self.db.execute(
                "INSERT OR REPLACE INTO ip_bans VALUES (?, ?, ?, ?)",
                (ip, until_after(hours, now), reason, now),
            )

    def unban_ip(self, ip):
        with self.db:
            cursor = self.db.execute("DELETE FROM ip_bans WHERE ip = ?", (ip,))
        return cursor.rowcount == 1

    def is_ip_banned(self, ip):
        row = self.db.execute(
            "SELECT 1 FROM ip_bans WHERE ip = ? AND (until IS NULL OR until > ?)",
            (ip, self.clock()),
        ).fetchone()
        return row is not None

    def prune(self):
        now = self.clock()
        with self.db:
            self.db.execute("DELETE FROM bans WHERE until IS NOT NULL AND until <= ?", (now,))
            self.db.execute("DELETE FROM ip_bans WHERE until IS NOT NULL AND until <= ?", (now,))

    def record(self, actor, action, target, detail=""):
        with self.db:
            self.db.execute(
                "INSERT INTO audit (at, actor, action, target, detail) VALUES (?, ?, ?, ?, ?)",
                (self.clock(), actor, action, target, detail),
            )

    def log(self, limit):
        return self.db.execute("SELECT * FROM audit ORDER BY id DESC LIMIT ?", (limit,)).fetchall()
