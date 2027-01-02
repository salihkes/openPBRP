"""Where the server's files live, as absolute paths."""

from dataclasses import dataclass, replace
from pathlib import Path

SERVER = Path(__file__).resolve().parent.parent
ROOT = SERVER.parent
WORLDS = "worlds"
BLOBS = "blobs"
FLAGS = "flags"
RECEIVED = "received"


@dataclass(frozen=True)
class Folders:
    config: Path = SERVER / "config"
    data: Path = SERVER / "data"
    assets: Path = SERVER / "assets"
    plugins: Path = SERVER / "plugins"
    web: Path = ROOT / "web" / "play"
    contract: Path = ROOT / "protocol" / "messages.json"

    def for_world(self, name):
        """The same folders for a further server, whose assets and data are kept apart."""
        return replace(self, assets=self.assets / WORLDS / name, data=self.data / WORLDS / name)
