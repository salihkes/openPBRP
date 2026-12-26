"""The flag library: PNG files the owner drops into assets/flags, indexed and checked."""

import hashlib
import io
import json
import logging
import re
import time

from PIL import Image

LOG = logging.getLogger("flags")
LABELS_FILE = "labels.json"
SUFFIX = ".png"
LONGEST_SIDE = 2048
LARGEST_BYTES = 2 * 1024 * 1024
LONGEST_LABEL = 64
MOST_FLAGS = 4096
RESCAN_SECONDS = 1.0


def _checked_sha(path, size):
    """The file's SHA-256 if it is an acceptable PNG, else None."""
    if size > LARGEST_BYTES:
        return None
    try:
        data = path.read_bytes()
        with Image.open(io.BytesIO(data)) as image:
            fits = image.format == "PNG" and max(image.size) <= LONGEST_SIDE
            image.verify()
    except Exception:
        return None
    return hashlib.sha256(data).hexdigest() if fits else None


class Flags:
    def __init__(self, folder, key_pattern, clock=time.monotonic):
        self.folder = folder
        self.key = re.compile(key_pattern)
        self.clock = clock
        self._seen = {}
        self._flags = {}
        self._listing = []
        self._stamp = None
        self._checked_at = None

    def listing(self):
        """Every flag as id, label and sha256, sorted by id."""
        self._refresh()
        return self._listing

    def has(self, flag_id):
        self._refresh()
        return flag_id in self._flags

    def file(self, flag_id):
        """The path and sha256 of a flag, or None."""
        self._refresh()
        return self._flags.get(flag_id)

    def _refresh(self):
        now = self.clock()
        if self._checked_at is not None and now - self._checked_at < RESCAN_SECONDS:
            return
        self._checked_at = now
        stamp = self._folder_stamp()
        if stamp == self._stamp:
            return
        self._stamp = stamp
        self._rebuild(stamp)

    def _folder_stamp(self):
        if not self.folder.is_dir():
            return ()
        entries = []
        for path in self.folder.iterdir():
            if path.suffix.lower() != SUFFIX and path.name != LABELS_FILE:
                continue
            try:
                stat = path.stat()
            except OSError:
                continue
            entries.append((path.name, stat.st_mtime_ns, stat.st_size))
        return tuple(sorted(entries))

    def _rebuild(self, stamp):
        labels = self._labels()
        seen, flags = {}, {}
        for name, mtime, size in stamp:
            if name == LABELS_FILE or len(flags) >= MOST_FLAGS:
                continue
            flag_id = name[:-len(SUFFIX)].lower()
            sha = self._sha(name, mtime, size)
            seen[name] = (mtime, size, sha)
            if sha is None or flag_id in flags or not self.key.fullmatch(flag_id):
                LOG.warning("skipped flag %s", name)
                continue
            flags[flag_id] = (self.folder / name, sha)
        self._seen, self._flags = seen, flags
        self._listing = [
            {"id": flag_id, "label": self._label(labels, flag_id), "sha256": sha}
            for flag_id, (_, sha) in sorted(flags.items())
        ]
        LOG.info("%d flags", len(flags))

    def _sha(self, name, mtime, size):
        """Reads a file again only when it changed since the last scan."""
        known = self._seen.get(name)
        if known is not None and known[:2] == (mtime, size):
            return known[2]
        return _checked_sha(self.folder / name, size)

    def _labels(self):
        try:
            labels = json.loads((self.folder / LABELS_FILE).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return {}
        return labels if isinstance(labels, dict) else {}

    def _label(self, labels, flag_id):
        label = labels.get(flag_id)
        if not isinstance(label, str) or not label:
            label = flag_id.replace("_", " ").title()
        return label[:LONGEST_LABEL]
