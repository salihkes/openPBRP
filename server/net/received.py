"""Files another game sends for its visitors: each is checked, then kept under its own hash."""

import hashlib
import io
import json
import os
import struct
import tempfile

from PIL import Image

try:
    import brotli
except ImportError:  # Without it files are sent as they are.
    brotli = None

MIB = 1 << 20
GLB_MAGIC = b"glTF"
GLB_VERSION = 2
GLB_HEADER = struct.Struct("<4sII")
GLB_CHUNK = struct.Struct("<II")
GLB_JSON, GLB_BINARY = 0x4E4F534A, 0x004E4942
EMBEDDED = "data:"
LONGEST_SIDE = 8192
PICTURES = {"png": "PNG", "webp": "WEBP", "jpg": "JPEG"}
MODEL, DATA = "glb", "json"
# Nothing that can be run is among them.
KINDS = frozenset({MODEL, DATA, *PICTURES})
# Kinds a browser is sent a smaller copy of, kept beside the file; pictures are packed already.
PACKED_KINDS = frozenset({MODEL, DATA})
PACKED_SUFFIX = ".br"
PACK_QUALITY = 9
PACK_WINDOW_BITS = 24


class Unfit(ValueError):
    """The file is not what its name says, or is of a kind that is not taken."""


class Received:
    """The folder of received files; `largest` and `room` are bytes, for one file and for all."""

    def __init__(self, folder, largest, room):
        self.folder = folder
        self.largest = largest
        self.room = room
        self._held = None

    def path(self, name):
        return self.folder / name

    def has(self, name):
        return self.path(name).is_file()

    def refusal(self, name, size):
        """Why a file of this name and size cannot be taken, or an empty string."""
        if name.rpartition(".")[2] not in KINDS:
            return "Files of that kind are not taken."
        if size > self.largest:
            return "That file is too large."
        if self._used() + size > self.room:
            return "There is no room for that file."
        return ""

    def keep(self, name, content):
        """Stores the bytes under `name`; raises Unfit unless they are what the name says."""
        sha, _, kind = name.rpartition(".")
        if hashlib.sha256(content).hexdigest() != sha:
            raise Unfit("the bytes do not match the name")
        CHECKS[kind](content)
        self.folder.mkdir(parents=True, exist_ok=True)
        packed = smaller(content) if kind in PACKED_KINDS else None
        # The smaller copy is there before the file is: whoever is sent the file may be sent it.
        if packed is not None:
            self._write(name + PACKED_SUFFIX, packed)
        self._write(name, content)
        self._held = None

    def _write(self, name, content):
        handle, partial = tempfile.mkstemp(dir=self.folder, prefix=".part-")
        with os.fdopen(handle, "wb") as file:
            file.write(content)
        os.replace(partial, self.path(name))

    def _used(self):
        if self._held is None:
            files = self.folder.iterdir() if self.folder.is_dir() else ()
            self._held = sum(file.stat().st_size for file in files if file.is_file())
        return self._held


def smaller(content):
    """The bytes as a browser unpacks them by itself, or None when that is no smaller."""
    if brotli is None:
        return None
    packed = brotli.compress(content, quality=PACK_QUALITY, lgwin=PACK_WINDOW_BITS)
    return packed if len(packed) < len(content) else None


def check_model(content):
    """A binary glTF 2 that holds everything it needs: no address outside itself."""
    if len(content) < GLB_HEADER.size + GLB_CHUNK.size:
        raise Unfit("too short for a model")
    magic, version, length = GLB_HEADER.unpack_from(content)
    if magic != GLB_MAGIC or version != GLB_VERSION or length != len(content):
        raise Unfit("not a binary glTF 2 file")
    chunks = list(_chunks(content))
    kinds = [kind for kind, _ in chunks]
    if kinds not in ([GLB_JSON], [GLB_JSON, GLB_BINARY]):
        raise Unfit("a model holds one description and at most one block of data")
    try:
        described = json.loads(chunks[0][1])
    except ValueError as error:
        raise Unfit("the model's description cannot be read") from error
    if not isinstance(described, dict):
        raise Unfit("the model's description is not an object")
    parts = [*_entries(described, "buffers"), *_entries(described, "images")]
    if not all(str(entry.get("uri", EMBEDDED)).startswith(EMBEDDED) for entry in parts):
        raise Unfit("the model points outside itself")


def _chunks(content):
    at = GLB_HEADER.size
    while at < len(content):
        if at + GLB_CHUNK.size > len(content):
            raise Unfit("the model is cut short")
        size, kind = GLB_CHUNK.unpack_from(content, at)
        at += GLB_CHUNK.size
        if size % 4 or at + size > len(content):
            raise Unfit("the model is cut short")
        yield kind, content[at:at + size]
        at += size


def _entries(described, part):
    listed = described.get(part, [])
    if not isinstance(listed, list) or not all(isinstance(entry, dict) for entry in listed):
        raise Unfit(f"the model's {part} cannot be read")
    return listed


def check_picture(kind, content):
    try:
        with Image.open(io.BytesIO(content), formats=[PICTURES[kind]]) as picture:
            picture.verify()
            width, height = picture.size
    except Exception as error:
        raise Unfit("not a picture of that kind") from error
    if max(width, height) > LONGEST_SIDE:
        raise Unfit("the picture is too large")


def check_data(content):
    try:
        json.loads(content)
    except ValueError as error:
        raise Unfit("not JSON") from error


CHECKS = {
    MODEL: check_model,
    DATA: check_data,
    **{kind: (lambda content, kind=kind: check_picture(kind, content)) for kind in PICTURES},
}
