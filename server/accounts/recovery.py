"""Recovery codes: shown once, good for one use, kept only as hashes."""

import base64
import secrets

from server.accounts.digest import digest

CODES = 8
GROUPS = 4
GROUP_LENGTH = 4
SEPARATOR = "-"


def _new_code():
    length = GROUPS * GROUP_LENGTH
    raw = base64.b32encode(secrets.token_bytes(length)).decode().lower()[:length]
    return SEPARATOR.join(raw[i:i + GROUP_LENGTH] for i in range(0, length, GROUP_LENGTH))


def _stored(account_id, code):
    return digest(f"{account_id}:{code}")


class RecoveryCodes:
    def __init__(self, db):
        self.db = db

    def fresh(self, account_id):
        """Replaces the account's codes and returns the new ones."""
        codes = [_new_code() for _ in range(CODES)]
        rows = [(account_id, _stored(account_id, code)) for code in codes]
        with self.db:
            self.db.execute("DELETE FROM recovery_codes WHERE account_id = ?", (account_id,))
            self.db.executemany("INSERT INTO recovery_codes VALUES (?, ?)", rows)
        return codes

    def use(self, account_id, code):
        """Whether the code was the account's; a code that was is gone."""
        with self.db:
            cursor = self.db.execute(
                "DELETE FROM recovery_codes WHERE account_id = ? AND code_hash = ?",
                (account_id, _stored(account_id, code)),
            )
        return cursor.rowcount == 1
