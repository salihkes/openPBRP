"""Says when a visitor's pack is older than the files of the game it was built from."""

import hashlib
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCES = ROOT / "server/config/visitor_sources.json"
ASSETS = ROOT / "server/assets"
MANIFEST = "manifest.json"
BLOBS = ASSETS / "blobs"
MAGIC = 0x43504447
FORMAT = 4
VISITOR = "visitor"
PROJECT = "res://"
MOST_SHOWN = 8
HEADER_BYTES = 40
# What follows each file's offset and size in a pack's directory.
CHECKSUM_AND_FLAGS = 16 + 4


def files_of(pack):
    """{path: bytes} of a pack file as the client's inspector reads one; {} when it is none."""
    data = pack.read_bytes()
    if len(data) < HEADER_BYTES or struct.unpack_from("<II", data) != (MAGIC, FORMAT):
        return {}
    base, directory = struct.unpack_from("<QQ", data, 24)
    count, = struct.unpack_from("<I", data, directory)
    at, found = directory + 4, {}
    for _ in range(count):
        path, offset, size, at = _entry(data, at)
        found[path] = data[base + offset:base + offset + size]
    return found


def _entry(data, at):
    """The path, offset and size of the file listed at `at`, and where the next one is listed."""
    length, = struct.unpack_from("<I", data, at)
    path_end = at + 4 + length
    path = data[at + 4:path_end].rstrip(b"\0").decode().removeprefix(PROJECT)
    offset, size = struct.unpack_from("<QQ", data, path_end)
    return path, offset, size, path_end + 16 + CHECKSUM_AND_FLAGS


def listed_apart(packed):
    """{path: sha256} of the files a pack says come by themselves."""
    apart = {}
    for path, content in packed.items():
        apart.update(_listing(path, content))
    return {name.removeprefix(PROJECT): entry["sha256"] for name, entry in apart.items()
            if isinstance(entry, dict) and isinstance(entry.get("sha256"), str)}


def _listing(path, content):
    """The `files` of a json file that has them, otherwise {}."""
    if not path.endswith(".json"):
        return {}
    try:
        files = json.loads(content).get("files")
    except (ValueError, AttributeError):
        return {}
    return files if isinstance(files, dict) else {}


def differences(pack, project):
    """What of a pack is not what the project now has: [text], what the pack holds first."""
    packed = files_of(pack)
    if not packed:
        return [f"{pack.name} cannot be read as a pack"]
    held = [_changed(path, project / path, content) for path, content in sorted(packed.items())]
    apart = [_changed_apart(path, project / path, sha)
             for path, sha in sorted(listed_apart(packed).items())]
    return [said for said in held + apart if said]


def _changed(path, source, content):
    if not source.is_file():
        return f"{path}: the project no longer has it"
    return "" if source.read_bytes() == content else f"{path}: changed in the project"


def _changed_apart(path, source, sha):
    listed = f"{path}: listed to come by itself"
    if not source.is_file():
        return f"{listed}, and the project no longer has it"
    is_same = hashlib.sha256(source.read_bytes()).hexdigest() == sha
    return "" if is_same else f"{listed} under a hash the project's file no longer has"


def manifests(servers):
    paths = [ASSETS / MANIFEST, *sorted((ASSETS / "worlds").glob(f"*/{MANIFEST}"))]
    return [path for path in paths if not servers or path.parent.name in servers]


def stale(sources, servers=()):
    """{pack id: [differences]} for every visitor's pack listed whose project is named."""
    found = {}
    for manifest in manifests(servers):
        packs = json.loads(manifest.read_text(encoding="utf-8")).get("packs", {})
        named = {key: entry for key, entry in packs.items()
                 if entry.get("kind") == VISITOR and key in sources and key not in found}
        for key, entry in named.items():
            found[key] = _compared(BLOBS / f"{entry['sha256']}.pck", Path(sources[key]))
    return {key: said for key, said in found.items() if said}


def _compared(pack, project):
    if not pack.is_file() or not project.is_dir():
        return [f"{pack.name} or {project} is not here"]
    return differences(pack, project)


def main():
    if not SOURCES.exists():
        return 0
    found = stale(json.loads(SOURCES.read_text(encoding="utf-8")), set(sys.argv[1:]))
    for key, said in found.items():
        bar = "!" * 78
        print(f"\n{bar}\nWARNING: visitor pack {key} is OLDER than the game it was built from: "
              f"{len(said)} files differ.\nWhat it draws here is not what that game draws now. "
              "Build it again there and take it with packs.sh --take.", file=sys.stderr)
        for line in said[:MOST_SHOWN]:
            print(f"  {line}", file=sys.stderr)
        if len(said) > MOST_SHOWN:
            print(f"  ... and {len(said) - MOST_SHOWN} more", file=sys.stderr)
        print(bar, file=sys.stderr)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
