"""Sign-in sessions as the database keeps them: the hash of each token, never the token."""

import secrets
import time

from server.accounts.digest import digest

SESSION_SECONDS = 30 * 24 * 60 * 60
REFRESH_SECONDS = 60 * 60
SESSIONS_PER_ACCOUNT = 20
TOKEN_BYTES = 32


class Sessions:
    def __init__(self, db, clock=time.time):
        self.db = db
        self.clock = clock

    def start(self, account_id):
        """A new session token for the account; its oldest sessions beyond the limit end."""
        token = secrets.token_urlsafe(TOKEN_BYTES)
        with self.db:
            self.db.execute(
                "INSERT INTO sessions VALUES (?, ?, ?)",
                (digest(token), account_id, self.clock() + SESSION_SECONDS),
            )
            self.db.execute(
                "DELETE FROM sessions WHERE account_id = ? AND token_hash NOT IN ("
                "SELECT token_hash FROM sessions WHERE account_id = ? "
                "ORDER BY expires DESC LIMIT ?)",
                (account_id, account_id, SESSIONS_PER_ACCOUNT),
            )
        return token

    def owner(self, token):
        """The id of the account a live token belongs to, or None; using the token extends it."""
        now = self.clock()
        row = self.db.execute(
            "SELECT account_id, expires FROM sessions WHERE token_hash = ?", (digest(token),)
        ).fetchone()
        if row is None or row["expires"] <= now:
            return None
        if row["expires"] - now < SESSION_SECONDS - REFRESH_SECONDS:
            self._extend(token, now + SESSION_SECONDS)
        return row["account_id"]

    def end(self, token):
        with self.db:
            self.db.execute("DELETE FROM sessions WHERE token_hash = ?", (digest(token),))

    def end_all(self, account_id, keep=""):
        """Ends every session of the account except the one whose token is `keep`."""
        with self.db:
            self.db.execute(
                "DELETE FROM sessions WHERE account_id = ? AND token_hash != ?",
                (account_id, digest(keep)),
            )

    def prune(self):
        with self.db:
            self.db.execute("DELETE FROM sessions WHERE expires <= ?", (self.clock(),))

    def _extend(self, token, expires):
        with self.db:
            self.db.execute(
                "UPDATE sessions SET expires = ? WHERE token_hash = ?", (expires, digest(token))
            )
