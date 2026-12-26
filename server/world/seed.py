"""The world's seed: one number that stays the same for the life of the database."""

import secrets

KEY = "seed"
LIMIT = 2 ** 31


def stored_seed(db):
    """The seed the database holds, made on first use."""
    row = db.execute("SELECT value FROM meta WHERE key = ?", (KEY,)).fetchone()
    if row is not None:
        return int(row["value"])
    seed = secrets.randbelow(LIMIT)
    with db:
        db.execute("INSERT INTO meta VALUES (?, ?)", (KEY, str(seed)))
    return seed
