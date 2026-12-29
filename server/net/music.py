"""The song a server may have for its players to hear while its world loads."""

import hashlib

FILE = "loading.mp3"


def version_of(assets):
    """The SHA-256 of the song in a server's assets, or an empty string when it has none."""
    path = assets / FILE
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else ""
