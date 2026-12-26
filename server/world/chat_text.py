"""Chat text as it is relayed: no control characters, one space between words."""

import unicodedata

CONTROL_CATEGORIES = ("Cc", "Cs")
DIRECTION_MARKS = frozenset("\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069")


def clean_text(text):
    """Chat text without control characters, with runs of whitespace made one space."""
    return " ".join("".join(_kept(char) for char in text).split())


def _kept(char):
    """What stays of one character: a space for whitespace, nothing for a control or a mark."""
    if char.isspace():
        return " "
    if unicodedata.category(char) in CONTROL_CATEGORIES or char in DIRECTION_MARKS:
        return ""
    return char
