"""What a district bake hands to the import: stored pieces, their packs, finishes and the index."""

import json
import re
import shutil
from pathlib import Path

import numpy as np

import district_meshes as meshes

ROOT = Path(__file__).resolve().parents[2]
CONTENT = ROOT / "client" / "content"
INDEX = "districts.json"
OUTLINES = "districts"
OUTLINE_FINISH = "~outline"
MID_SUFFIX = "~mid"
# Metres from a viewer at which each kind of piece is fetched.
REACH = {"outline": 600.0, "mid": 110.0, "solid": 60.0, "near": 32.0, "rooms": 12.0}
# Positions packed into 16 bits stay within a millimetre up to this size.
PACKED_SPAN = 60.0
# A player who needs one piece fetches its whole pack, so packs stay small. They are sent
# compressed whole: this many plain bytes is a download of about a third.
PACK_BYTES = 4_000_000
PACK_KINDS = (("base", ("mid", "solid")), ("near", ("near",)), ("rooms", ("room",)))
# What a texture stored again with loss weighs beside the file it came from, and how many such
# bytes a pack of textures holds: they do not shrink further when sent.
TEXTURE_SHARE = 0.45
TEXTURE_PACK_BYTES = 2_500_000
RELIEF_SLOT = "normal_texture"
RELIEF_QUALITY = 0.85
COLOUR_QUALITY = 0.8
COARSE_SLOTS = ("albedo_texture", "emission_texture")
ALPHA_BLEND = "1"
WHITE = 0.998
# Bytes a vertex takes with its position and normal alone, packed and plain.
PACKED_VERTEX = 12
PLAIN_VERTEX = 16
SHORT_INDEX = 65536
OUTLINE_VALUES = {"vertex_color_use_as_albedo": "true", "cull_mode": "2", "roughness": "0.85"}
COLOUR = re.compile(r"Color\(([^)]*)\)")
WHITE_COLOUR = "Color(1, 1, 1, 1)"


class Plan:
    """Everything the import is to make: pieces with their arrays, and the finishes they wear."""

    def __init__(self, folder, map_name, blob):
        self.folder = folder
        self.map_name = map_name
        self.blob = blob
        self.pieces = []
        self.finishes = {}
        self.packs = []
        self.textures = {}

    def put(self, array):
        at = self.blob.tell()
        data = np.ascontiguousarray(array).tobytes()
        self.blob.write(data)
        return [at, len(data)]

    def piece(self, name, origin, surfaces=(), faces=None):
        """Stores one scene's content, or nothing and None when there is none to store.

        Each surface is (finish, mesh, columns).
        """
        stored = [self._surface(*surface) for surface in surfaces if len(surface[1][1])]
        has_faces = faces is not None and len(faces)
        if not stored and not has_faces:
            return None
        record = {
            "name": name, "origin": [float(x) for x in origin], "surfaces": stored,
            "lights": [], "bytes": sum(surface["bytes"] for surface in stored),
        }
        if has_faces:
            record["faces"] = self.put(faces.astype("<f4"))
            record["bytes"] += faces.size * 4
        self.pieces.append(record)
        return record

    def _surface(self, finish, mesh, columns):
        rows, index = mesh
        self.finishes.setdefault(finish, len(self.finishes))
        span = np.ptp(rows[:, meshes.POSITION], axis=0).max()
        packed = "tangent" in columns and span <= PACKED_SPAN
        record = {
            "finish": finish, "packed": bool(packed),
            "index": self.put(index.astype("<i4")),
            "position": self.put(rows[:, meshes.POSITION]),
            "normal": self.put(_unit(rows[:, meshes.NORMAL])),
        }
        weight = PACKED_VERTEX if packed else PLAIN_VERTEX
        if packed or "relief" in columns:
            record["tangent"] = self.put(_tangents(rows))
            weight += 0 if packed else 4
        if "colour" in columns and rows[:, meshes.COLOUR][:, :3].min() < WHITE:
            record["colour"] = self.put(rows[:, meshes.COLOUR])
            weight += 4
        if "uv" in columns:
            record["uv"] = self.put(rows[:, meshes.UV])
            weight += 4 if packed else 8
        index_bytes = 2 if len(rows) <= SHORT_INDEX else 4
        record["bytes"] = len(rows) * weight + len(index) * index_bytes
        return record

    def assign_packs(self, first, source):
        """Names the pack of each piece from first on: one kind of piece a pack, none large."""
        for kind, wanted in PACK_KINDS:
            pieces = [piece for piece in self.pieces[first:] if _kind(piece) in wanted]
            self._fill_packs(pieces, f"{self.map_name}_{source}_{kind}")

    def _fill_packs(self, pieces, stem):
        used = PACK_BYTES
        for piece in pieces:
            if used + piece["bytes"] > PACK_BYTES:
                used = 0
                self.packs.append(f"{stem}{sum(1 for pack in self.packs if pack.startswith(stem))}")
            used += piece["bytes"]
            piece["pack"] = self.packs[-1]

    def file(self, piece):
        folder = piece.get("pack", f"{self.map_name}/{OUTLINES}")
        return f"res://content/{folder}/{piece['name']}.scn"


def write(plan, districts, surfaces, table, raw):
    """Writes the plan for the import and the index the game reads, replacing the last bake."""
    homes = _place_finishes(plan, surfaces, raw)
    _remove_previous(plan.map_name)
    _write_plan(plan, homes, surfaces, raw)
    index = {
        "version": 1, "reach": {**REACH, **table.get("reach", {})}, "packs": plan.packs,
        "districts": [_index_entry(district, homes) for district in districts],
    }
    (CONTENT / plan.map_name / INDEX).write_text(json.dumps(index, separators=(",", ":")))


def colour(text):
    """The numbers of a colour as a scene file writes it."""
    return np.array([float(x) for x in COLOUR.match(text).group(1).split(",")])


def _kind(piece):
    return piece["name"].rsplit("_", 1)[1].rstrip("0123456789")


def _remove_previous(map_name):
    """Deletes the packs the last bake of this map made, so none it no longer makes linger."""
    index = CONTENT / map_name / INDEX
    packs = json.loads(index.read_text())["packs"] if index.exists() else []
    for pack in packs:
        if pack.startswith(map_name + "_"):
            shutil.rmtree(CONTENT / pack, ignore_errors=True)
    shutil.rmtree(CONTENT / map_name / OUTLINES, ignore_errors=True)


def _place_finishes(plan, surfaces, raw):
    """Decides the pack of every finish and texture in use; returns finish -> [file, packs]."""
    used = sorted(plan.finishes, key=plan.finishes.get)
    coarse = []
    fine = []
    for finish in used:
        if finish == OUTLINE_FINISH:
            continue
        coarse += _finish_textures(finish, surfaces).values() if _is_mid(finish) else []
        fine += _finish_textures(finish, surfaces).values()
    coarse = list(dict.fromkeys(coarse))
    fine = [texture for texture in dict.fromkeys(fine) if texture not in coarse]
    stem = f"{plan.map_name}_surfaces_"
    _fill_texture_packs(coarse, stem + "a", raw, plan)
    _fill_texture_packs(fine, stem + "b", raw, plan)
    if stem + "a0" not in plan.packs:
        plan.packs.append(stem + "a0")
    return {finish: _finish_home(finish, surfaces, plan) for finish in used}


def _is_mid(finish):
    return finish.endswith(MID_SUFFIX)


def _fill_texture_packs(textures, stem, raw, plan):
    used = TEXTURE_PACK_BYTES
    for texture in textures:
        weight = (raw / "textures" / f"{texture}.res").stat().st_size * TEXTURE_SHARE
        if used + weight > TEXTURE_PACK_BYTES:
            used = 0
            plan.packs.append(f"{stem}{sum(1 for pack in plan.packs if pack.startswith(stem))}")
        used += weight
        plan.textures[texture] = plan.packs[-1]


def _finish_home(finish, surfaces, plan):
    if finish == OUTLINE_FINISH:
        return [f"res://content/{plan.map_name}/{OUTLINES}/outline.res", []]
    packs = [plan.textures[texture] for texture in _finish_textures(finish, surfaces).values()]
    # A finish lives with the last texture it needs, so nothing coarse waits on anything fine.
    home = max(packs) if packs else f"{plan.map_name}_surfaces_a0"
    stem = finish.replace(MID_SUFFIX, "_mid")
    return [f"res://content/{home}/{stem}.res", sorted(set(packs + [home]))]


def _finish_textures(finish, surfaces):
    """slot -> texture of a finish; the simplified kind keeps only what shows from afar."""
    record = surfaces["surfaces"][finish.removesuffix(MID_SUFFIX)]
    if not _is_mid(finish):
        return record["textures"]
    return {slot: key for slot, key in record["textures"].items() if slot in COARSE_SLOTS}


def _finish_record(finish, surfaces, plan, file):
    if finish == OUTLINE_FINISH:
        return {"file": file, "name": "outline", "values": OUTLINE_VALUES, "textures": {}}
    record = surfaces["surfaces"][finish.removesuffix(MID_SUFFIX)]
    values = dict(record["values"])
    if _is_mid(finish):
        values.pop("normal_enabled", None)
    if _is_mid(finish) and values.get("transparency") == ALPHA_BLEND:
        del values["transparency"]
        shade = colour(values.get("albedo_color", WHITE_COLOUR))[:3]
        values["albedo_color"] = "Color(%s, %s, %s, 1)" % tuple(shade)
    textures = {
        slot: _texture_file(key, plan) for slot, key in _finish_textures(finish, surfaces).items()
    }
    return {"file": file, "name": record["name"], "values": values, "textures": textures}


def _texture_file(key, plan):
    return f"res://content/{plan.textures[key]}/{key}.res"


def _write_plan(plan, homes, surfaces, raw):
    reliefs = {
        record["textures"][RELIEF_SLOT]
        for record in surfaces["surfaces"].values() if RELIEF_SLOT in record["textures"]
    }
    out = {
        "pieces": [{**piece, "file": plan.file(piece)} for piece in plan.pieces],
        "finishes": {
            finish: _finish_record(finish, surfaces, plan, file)
            for finish, (file, _) in homes.items()
        },
        "textures": [
            {
                "file": _texture_file(key, plan), "from": str(raw / "textures" / f"{key}.res"),
                "quality": RELIEF_QUALITY if key in reliefs else COLOUR_QUALITY,
            }
            for key in plan.textures
        ],
        "packs": plan.packs,
        "outlines": f"res://content/{plan.map_name}/{OUTLINES}",
    }
    (plan.folder / "plan.json").write_text(json.dumps(out))


def _index_entry(district, homes):
    entry = {
        "id": district["id"], **_box_entry(district["box"]),
        "near": [_reference(piece, homes) for piece in district["near"]],
        "rooms": [
            {**_reference(room["piece"], homes), **_box_entry(room["box"])}
            for room in district["rooms"]
        ],
    }
    if district["outline"] is not None:
        entry["outline"] = f"{OUTLINES}/{district['outline']['name']}.scn"
    for kind in ("mid", "solid"):
        if district[kind] is not None:
            entry[kind] = _reference(district[kind], homes)
    return entry


def _box_entry(box):
    return {
        "centre": [round(float(x), 3) for x in box["centre"]],
        "axes": [round(float(x), 5) for x in box["axes"].reshape(-1)],
        "half": [round(float(x), 2) for x in box["half"]],
    }


def _reference(piece, homes):
    needs = set()
    for surface in piece["surfaces"]:
        needs.update(homes[surface["finish"]][1])
    return {"pack": piece["pack"], "file": piece["name"] + ".scn", "needs": sorted(needs)}


def _unit(vectors):
    lengths = np.linalg.norm(vectors, axis=1, keepdims=True)
    unit = vectors / np.maximum(lengths, 1e-6)
    return np.where(lengths > 1e-6, unit, [0.0, 1.0, 0.0]).astype("<f4")


def _tangents(rows):
    """Tangents fit to pack: unit length, square to the normal, with a side."""
    normal = _unit(rows[:, meshes.NORMAL])
    tangent = rows[:, meshes.TANGENT][:, :3]
    tangent = tangent - normal * (tangent * normal).sum(axis=1, keepdims=True)
    lost = np.linalg.norm(tangent, axis=1) < 1e-4
    spare = np.where(np.abs(normal[:, :1]) < 0.9, [1.0, 0.0, 0.0], [0.0, 1.0, 0.0])
    tangent[lost] = np.cross(normal[lost], spare[lost])
    out = np.zeros((len(rows), 4), dtype="<f4")
    out[:, :3] = _unit(tangent)
    out[:, 3] = np.where(rows[:, meshes.TANGENT][:, 3] < 0.0, -1.0, 1.0)
    return out
