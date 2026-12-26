"""Where the server's files live, as absolute paths."""

from dataclasses import dataclass
from pathlib import Path

SERVER = Path(__file__).resolve().parent.parent
ROOT = SERVER.parent


@dataclass(frozen=True)
class Folders:
    config: Path = SERVER / "config"
    data: Path = SERVER / "data"
    assets: Path = SERVER / "assets"
    plugins: Path = SERVER / "plugins"
    web: Path = ROOT / "web" / "play"
    contract: Path = ROOT / "protocol" / "messages.json"
