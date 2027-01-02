"""What other games sign: a pass lets one of their players in, a grant lets one file be sent."""

import base64
import binascii
import json
import re

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
from cryptography.hazmat.primitives.serialization import load_pem_public_key

MARK = re.compile(r"[a-z0-9]{1,6}")
NAME = re.compile(r"[A-Za-z0-9_]{3,20}")
NONCE = re.compile(r"[A-Za-z0-9_-]{16,64}")
FILE = re.compile(r"[0-9a-f]{64}\.[a-z0-9]{1,8}")
# What says which of the two a claim is; a claim holds exactly one of them.
PASS, GRANT = "name", "file"
LONGEST_LIFE_SECONDS = 120
LONGEST_PASS = 1024
SEPARATOR = "."


class Gates:
    """`keys` maps the mark of each game let in to its public key; `addresses` are this server's."""

    def __init__(self, keys, addresses):
        self._keys = keys
        self._addresses = frozenset(addresses)
        self._used = {}

    def __bool__(self):
        return bool(self._keys)

    def visitor(self, text, now):
        """The name the pass's holder goes by here, or None when the pass is not good."""
        claim = self._taken(text, PASS, now)
        return None if claim is None else f"{claim['name']}@{claim['from']}"

    def file(self, text, now):
        """The name and size of the file a grant lets its holder send, or None."""
        claim = self._taken(text, GRANT, now)
        return None if claim is None else (claim["file"], claim["size"])

    def _taken(self, text, kind, now):
        """The claim of a good pass or grant, which from now on is used up; or None."""
        claim = self._claim(text)
        if claim is None or not _is_whole(claim, kind) or not self._is_fresh(claim, now):
            return None
        self._used[claim["nonce"]] = claim["until"]
        return claim

    def _claim(self, text):
        """What a well signed pass or grant says, or None."""
        payload, _, signature = text.partition(SEPARATOR)
        try:
            said = base64.urlsafe_b64decode(payload)
            claim = json.loads(said)
            self._keys[claim["from"]].verify(base64.urlsafe_b64decode(signature), said)
        except (ValueError, KeyError, TypeError, binascii.Error, InvalidSignature):
            return None
        return claim if isinstance(claim, dict) else None

    def _is_fresh(self, claim, now):
        self._used = {nonce: until for nonce, until in self._used.items() if until > now}
        return (
            claim["to"] in self._addresses
            and now < claim["until"] <= now + LONGEST_LIFE_SECONDS
            and claim["nonce"] not in self._used
        )


def _is_whole(claim, kind):
    """Whether the claim is a pass, or a grant, as `kind` asks, and nothing of it is missing."""
    texts = all(isinstance(claim.get(key), str) for key in ("to", kind, "nonce"))
    other = GRANT if kind == PASS else PASS
    if not texts or other in claim or not _is_number(claim.get("until")):
        return False
    if NONCE.fullmatch(claim["nonce"]) is None:
        return False
    if kind == PASS:
        return NAME.fullmatch(claim["name"]) is not None
    size = claim.get("size")
    return FILE.fullmatch(claim["file"]) is not None and type(size) is int and size > 0


def _is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def load(folder, listed, addresses):
    """The gates of one server from its `visitors` setting; the key files are in `folder`."""
    keys = {}
    for entry in listed:
        mark, file = _entry(entry)
        if mark in keys:
            raise SystemExit(f"visitors: {mark} is listed twice")
        keys[mark] = _public_key(folder / file)
    return Gates(keys, addresses)


def _entry(entry):
    fits = isinstance(entry, dict) and entry.keys() == {"mark", "key"}
    if not fits or not all(isinstance(value, str) for value in entry.values()):
        raise SystemExit("visitors: each entry needs a mark and a key file")
    if not MARK.fullmatch(entry["mark"]):
        raise SystemExit(f"visitors: {entry['mark']!r} cannot be a mark")
    return entry["mark"], entry["key"]


def _public_key(path):
    try:
        key = load_pem_public_key(path.read_bytes())
    except (OSError, ValueError) as error:
        raise SystemExit(f"visitors: {path} is not a public key: {error}") from error
    if not isinstance(key, Ed25519PublicKey):
        raise SystemExit(f"visitors: {path} is not an Ed25519 key")
    return key


def is_too_long(text):
    return len(text) > LONGEST_PASS
