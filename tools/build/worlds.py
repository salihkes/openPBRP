"""Signs the manifest of each of a site's servers, or of those named, from output/all_packs.json."""

import itertools
import json
import math
import sys
from copy import deepcopy
from fnmatch import fnmatchcase
from pathlib import Path

from server.core import config, directory
from server.core.paths import FLAGS, Folders
from tools.build.sign_manifest import MANIFEST, sign

ROOT = Path(__file__).resolve().parents[2]
CONTENT = ROOT / "client" / "content"
CLIENT_HALVES = ROOT / "client" / "plugins"
ALL_PACKS = ROOT / "output" / "all_packs.json"
MORPHS = "morphs.json"
SKY = "sky.json"
LIGHTING = "lighting.json"
LAMPS = ("every", "near")
SKY_TURNING = ("spin_hours", "tilt", "spin_phase", "solar_day_seconds")
SKY_ORBIT = ("parent", "a_m", "ecc", "inc", "asc", "peri", "mean_lon0", "period_days")
STAR = -1
VISITOR = "visitor"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def map_packs(body):
    """The map's own pack and those of the districts that stand on it."""
    districts = CONTENT / body / "districts.json"
    return {body, *(read(districts)["packs"] if districts.exists() else ())}


def shared_packs(row, packs):
    """The packs of no map: those the server's `shared` names, or all but the visitors' own."""
    if "shared" in row:
        return {key for key in packs if any(fnmatchcase(key, name) for name in row["shared"])}
    maps = [path.parent.name for path in CONTENT.glob("*/tiles.json")]
    return {key for key, entry in packs.items()
            if entry.get("kind") != VISITOR
            and not any(key == name or key.startswith(name + "_") for name in maps)}


def packs_of(row, body, packs):
    wanted = map_packs(body) | shared_packs(row, packs)
    missing = wanted - packs.keys()
    if missing:
        raise SystemExit(f"{row['id']}: missing packs {sorted(missing)}")
    return {key: entry for key, entry in packs.items() if key in wanted}


def catalog_of(catalog, packs, assets, default_flag):
    """The catalog without wearables the server has no pack for, with its own morphs, sky, lamps."""
    own = deepcopy(catalog)
    own["items"] = {key: item for key, item in own["items"].items() if item["pack"] in packs}
    if (assets / MORPHS).exists():
        own["morphs"] = read(assets / MORPHS)
        _refuse_unfit_morphs(own, assets / FLAGS, default_flag)
        own["default_look"].update(flag=default_flag, shape="auto", items=[])
    if (assets / SKY).exists():
        own["sky"] = read(assets / SKY)
        _refuse_unfit_sky(assets / SKY, own["sky"])
    if (assets / LIGHTING).exists():
        own["lighting"] = read(assets / LIGHTING)
        _refuse_unfit_lighting(assets / LIGHTING, own["lighting"])
    return own


def _refuse_unfit_lighting(path, lighting):
    """A word the game does not know would leave the lamps as they were, with nobody told."""
    fit = isinstance(lighting, dict) and set(lighting) == {"lamps"}
    if not fit or lighting["lamps"] not in LAMPS:
        raise SystemExit(f"{path}: says of its lamps something other than one of {LAMPS}")


def _refuse_unfit_morphs(catalog, flags, default_flag):
    if default_flag not in catalog["morphs"]:
        raise SystemExit(f"{flags}: the default flag {default_flag} is not a morph")
    for key, morph in catalog["morphs"].items():
        if morph["shape"] not in catalog["shapes"] or not (flags / f"{key}.png").is_file():
            raise SystemExit(f"{flags}: morph {key} has no picture or an unknown shape")


def _refuse_unfit_sky(path, sky):
    """A client draws a signed sky as it is written, so one it could not draw stops here."""
    try:
        home = sky["body"]
        bodies = {body["index"]: body for body in (home, *sky["neighbours"])}
        numbers = [sky["clock"]["unix_at_epoch"], sky["star"]["radius_m"],
                   *_three(sky["star"]["color"]), *_three(sky["band_axis"]),
                   *(home[key] for key in SKY_TURNING)]
        for body in bodies.values():
            numbers += [body["index"], body["radius_m"], *_three(body["color"])]
            numbers += [body["orbit"][key] for key in SKY_ORBIT]
        fit = (all(_is_number(number) for number in numbers)
               and isinstance(sky["neighbours"], list)
               and len(bodies) == len(sky["neighbours"]) + 1
               and any(sky["band_axis"])
               and home["spin_hours"] > 0 and home["solar_day_seconds"] > 0
               and all(isinstance(body["name"], str) and _goes_round(body, bodies)
                       for body in bodies.values()))
    except (KeyError, TypeError, ValueError):
        fit = False
    if not fit:
        raise SystemExit(f"{path}: not a sky the game can draw")


def _three(values):
    first, second, third = values
    return first, second, third


def _is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _goes_round(body, bodies):
    """A closed orbit whose chain of parents ends at the star."""
    orbit = body["orbit"]
    parent = orbit["parent"]
    for _ in bodies:
        if parent == STAR:
            return orbit["a_m"] > 0 and 0 <= orbit["ecc"] < 1 and orbit["period_days"] > 0
        parent = bodies[parent]["orbit"]["parent"]
    return False


def _refuse_missing_halves(row, plugins, packs):
    """A plugin's client half must be among the server's packs, or no client can start it."""
    for plugin_id in plugins:
        if (CLIENT_HALVES / plugin_id).is_dir() and plugin_id not in packs:
            raise SystemExit(f"{row['id']}: plugin {plugin_id} has a client half but no pack")


def _refuse_homeless_visitors(row, packs):
    """A client mounts a visitor's pack only in the folders its entry names."""
    for key, entry in packs.items():
        homes = entry.get("homes")
        fit = (isinstance(homes, list) and homes
               and all(isinstance(home, str) and home for home in homes))
        if entry.get("kind") == VISITOR and not fit:
            raise SystemExit(f"{row['id']}: visitor pack {key} names no folders of its own")


def _folders_meet(one, other):
    return one.startswith(other) or other.startswith(one)


def _names(entry, key):
    beside = entry.get("beside")
    return isinstance(beside, list) and key in beside


def _refuse_unlisted_neighbours(row, packs):
    """Two visitors' packs that share a folder must each name the other under `beside`: a client
    refuses the one it mounts second otherwise."""
    visitors = sorted(key for key, entry in packs.items() if entry.get("kind") == VISITOR)
    for key, other in itertools.combinations(visitors, 2):
        shares = any(_folders_meet(home, elsewhere) for home in packs[key]["homes"]
                     for elsewhere in packs[other]["homes"])
        named = _names(packs[key], other) and _names(packs[other], key)
        if shares and not named:
            raise SystemExit(f"{row['id']}: visitor packs {key} and {other} share a folder "
                             "and are not listed beside each other")


def build_one(row, settings, assets, everything):
    packs = packs_of(row, settings["body"], everything["packs"])
    _refuse_missing_halves(row, settings["plugins"], packs)
    _refuse_homeless_visitors(row, packs)
    _refuse_unlisted_neighbours(row, packs)
    catalog = catalog_of(everything["catalog"], packs, assets, settings["default_flag"])
    manifest = {**everything, "packs": packs, "catalog": catalog}
    assets.mkdir(parents=True, exist_ok=True)
    text = json.dumps(manifest, ensure_ascii=False, indent="\t")
    (assets / MANIFEST.name).write_text(text, encoding="utf-8")
    sign(ROOT, assets)
    print(f"{row['id']}: {len(packs)} packs")


def build(only=()):
    folders = Folders()
    everything = read(ALL_PACKS)
    servers = directory.load(folders.config, config.load(folders.config))
    unknown = set(only) - {row["id"] for row, _ in servers}
    if unknown:
        raise SystemExit(f"no server named {sorted(unknown)}")
    for index, (row, settings) in enumerate(servers):
        if only and row["id"] not in only:
            continue
        assets = folders.for_world(row["id"]).assets if index else folders.assets
        build_one(row, settings, assets, everything)


if __name__ == "__main__":
    build(sys.argv[1:])
