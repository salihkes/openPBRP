"""The one-way form in which session tokens and recovery codes are stored."""

import hashlib


def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()
