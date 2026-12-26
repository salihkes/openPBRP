"""Writes the build's short hash into the client, and with --page beside the served page."""
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLIENT = ROOT / "client"
HASHED_FOLDERS = [CLIENT / "src", CLIENT / "assets"]
HASHED_FILES = [
    CLIENT / "project.godot",
    ROOT / "protocol" / "messages.json",
    ROOT / "server" / "assets" / "manifest.json",
]
SKIPPED_SUFFIXES = {".uid", ".import"}
# The hash covers the client's sources, the contract and the content manifest.
IN_CLIENT = CLIENT / "data" / "build.json"
BESIDE_PAGE = ROOT / "web" / "play" / "build.json"
LENGTH = 16


def hashed_paths() -> list[Path]:
    paths = [path for path in HASHED_FILES if path.is_file()]
    for folder in HASHED_FOLDERS:
        paths += [p for p in folder.rglob("*") if p.is_file() and p.suffix not in SKIPPED_SUFFIXES]
    return sorted(paths)


def build_id() -> str:
    digest = hashlib.sha256()
    for path in hashed_paths():
        digest.update(path.relative_to(ROOT).as_posix().encode())
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()[:LENGTH]


def main() -> None:
    if "--page" in sys.argv:
        BESIDE_PAGE.write_text(IN_CLIENT.read_text())
        print("build beside the page:", json.loads(IN_CLIENT.read_text())["build"])
        return
    IN_CLIENT.write_text(json.dumps({"build": build_id()}) + "\n")
    print("build:", json.loads(IN_CLIENT.read_text())["build"])


if __name__ == "__main__":
    main()
