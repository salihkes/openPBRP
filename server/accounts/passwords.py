"""Password hashing with Argon2id, kept off the event loop."""

import asyncio
import secrets
import unicodedata

from argon2 import PasswordHasher, Type
from argon2.exceptions import InvalidHashError, VerificationError

# Each hash holds its memory cost for its whole run, so few run at once.
WORKERS = 2


def _normal(password):
    """One spelling for text that keyboards can compose in more than one way."""
    return unicodedata.normalize("NFC", password)


class Passwords:
    def __init__(self, cost):
        self._hasher = PasswordHasher(
            time_cost=cost["time_cost"],
            memory_cost=cost["memory_kib"],
            parallelism=cost["parallelism"],
            type=Type.ID,
        )
        self._slots = asyncio.Semaphore(WORKERS)
        self._decoy = self._hasher.hash(secrets.token_urlsafe(32))

    async def hash(self, password):
        async with self._slots:
            return await asyncio.to_thread(self._hasher.hash, _normal(password))

    async def matches(self, stored, password):
        """False for a wrong password and for no stored hash, after the same amount of work."""
        async with self._slots:
            right = await asyncio.to_thread(self._verify, stored or self._decoy, _normal(password))
        return right and stored is not None

    def unusable(self):
        """A hash no password matches, for an account that must be recovered."""
        return self._hasher.hash(secrets.token_urlsafe(32))

    def is_stale(self, stored):
        return self._hasher.check_needs_rehash(stored)

    def _verify(self, stored, password):
        try:
            return self._hasher.verify(stored, password)
        except (VerificationError, InvalidHashError):
            return False
