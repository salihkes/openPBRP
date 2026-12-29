"""Makes and signs the manifest of each of a site's servers from output/all_packs.json."""

import json
from copy import deepcopy
from fnmatch import fnmatchcase
from pathlib import Path

from server.core import config, directory
from server.core.paths import FLAGS, Folders
from tools.build.sign_manifest import MANIFEST, sign

ROOT = Path(__file__).resolve().parents[2]
CONTENT = ROOT / "client" / "content"
ALL_PACKS = ROOT / "output" / "all_packs.json"
MORPHS = "morphs.json"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def map_packs(body):
    """The map's own pack and those of the districts that stand on it."""
    districts = CONTENT / body / "districts.json"
    return {body, *(read(districts)["packs"] if districts.exists() else ())}


def shared_packs(row, packs):
    """The packs that belong to no map: all of them, or those the server's `shared` names."""
    if "shared" in row:
        return {key for key in packs if any(fnmatchcase(key, name) for name in row["shared"])}
    maps = [path.parent.name for path in CONTENT.glob("*/tiles.json")]
    return {key for key in packs
            if not any(key == name or key.startswith(name + "_") for name in maps)}


def packs_of(row, body, packs):
    wanted = map_packs(body) | shared_packs(row, packs)
    missing = wanted - packs.keys()
    if missing:
        raise SystemExit(f"{row['id']}: missing packs {sorted(missing)}")
    return {key: entry for key, entry in packs.items() if key in wanted}


def catalog_of(catalog, packs, assets, default_flag):
    """The catalog without wearables the server has no pack for, with its morphs if it has any."""
    own = deepcopy(catalog)
    own["items"] = {key: item for key, item in own["items"].items() if item["pack"] in packs}
    if (assets / MORPHS).exists():
        own["morphs"] = read(assets / MORPHS)
        _refuse_unfit_morphs(own, assets / FLAGS, default_flag)
        own["default_look"].update(flag=default_flag, shape="auto", items=[])
    return own


def _refuse_unfit_morphs(catalog, flags, default_flag):
    if default_flag not in catalog["morphs"]:
        raise SystemExit(f"{flags}: the default flag {default_flag} is not a morph")
    for key, morph in catalog["morphs"].items():
        if morph["shape"] not in catalog["shapes"] or not (flags / f"{key}.png").is_file():
            raise SystemExit(f"{flags}: morph {key} has no picture or an unknown shape")


def build_one(row, settings, assets, everything):
    packs = packs_of(row, settings["body"], everything["packs"])
    catalog = catalog_of(everything["catalog"], packs, assets, settings["default_flag"])
    manifest = {**everything, "packs": packs, "catalog": catalog}
    assets.mkdir(parents=True, exist_ok=True)
    text = json.dumps(manifest, ensure_ascii=False, indent="\t")
    (assets / MANIFEST.name).write_text(text, encoding="utf-8")
    sign(ROOT, assets)
    print(f"{row['id']}: {len(packs)} packs")


def build():
    folders = Folders()
    everything = read(ALL_PACKS)
    servers = directory.load(folders.config, config.load(folders.config))
    for index, (row, settings) in enumerate(servers):
        assets = folders.for_world(row["id"]).assets if index else folders.assets
        build_one(row, settings, assets, everything)


if __name__ == "__main__":
    build()
