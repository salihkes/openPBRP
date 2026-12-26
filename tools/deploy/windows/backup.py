"""Copies every database under server/data into backups/, safely while the server runs."""
import sqlite3
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "server" / "data"
BACKUPS = ROOT / "backups"
KEEP = 14


def copy_database(source: Path, folder: Path) -> None:
    target = folder / source.relative_to(DATA)
    target.parent.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(source) as live, sqlite3.connect(target) as copy:
        live.backup(copy)
    copy.close()
    live.close()


def prune() -> None:
    kept = sorted(folder for folder in BACKUPS.iterdir() if folder.is_dir())
    for folder in kept[:-KEEP]:
        for path in sorted(folder.rglob("*"), reverse=True):
            path.rmdir() if path.is_dir() else path.unlink()
        folder.rmdir()


def main() -> None:
    folder = BACKUPS / time.strftime("%Y-%m-%d_%H%M")
    databases = sorted(DATA.rglob("*.sqlite3"))
    for source in databases:
        copy_database(source, folder)
    prune()
    print(f"backed up {len(databases)} database(s) to {folder}")


if __name__ == "__main__":
    main()
