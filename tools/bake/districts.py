"""Cuts exported scenes into districts: pieces a player downloads one by one as they come near."""

import argparse
import json
import subprocess
from pathlib import Path

import numpy as np

import district_meshes as meshes
import district_plan
from district_plan import MID_SUFFIX, OUTLINE_FINISH, Plan

TOOL_SOURCE = Path(__file__).with_name("visibility.cpp")
MID_ERROR = 0.08
OUTLINE_ERROR = 0.7
# The share of its triangles a tree or other loose growth keeps in the simplified outside:
# modelled twigs and leaves, and flat cards of leaves.
LOOSE_SHARE = 0.12
CARD_SHARE = 0.4
NEAR_PIECE_BYTES = 2_500_000
# Bytes a vertex and an index are counted as when a piece is being filled.
VERTEX_BYTES = 20
INDEX_BYTES = 2
ALPHA_SCISSOR = "2"
# How many points are enough to find which way a district is longest.
BOX_SAMPLES = 20000


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("table", type=Path)
    parser.add_argument("raw", type=Path, help="folder the export wrote")
    parser.add_argument("work", type=Path, help="folder for the plan the import reads")
    args = parser.parse_args()
    table = json.loads(args.table.read_text())
    args.work.mkdir(parents=True, exist_ok=True)
    tool = _built_tool(args.work)
    surfaces = json.loads((args.raw / "surfaces.json").read_text())
    districts = []
    with open(args.work / "plan.bin", "wb") as blob:
        plan = Plan(args.work, table["map"], blob)
        for source in table["sources"]:
            districts += _bake_source(source, args.raw, plan, surfaces, tool)
    district_plan.write(plan, districts, surfaces, table, args.raw)


def _built_tool(work):
    tool = work / "visibility"
    if not tool.exists() or tool.stat().st_mtime < TOOL_SOURCE.stat().st_mtime:
        command = ["c++", "-O3", "-std=c++17", "-o", str(tool), str(TOOL_SOURCE)]
        subprocess.run(command, check=True)
    return tool


def _bake_source(source, raw, plan, surfaces, tool):
    parts, faces, lights = _load(raw, source["id"])
    origin = _recentre(parts, lights)
    faces = (faces - origin).astype(np.float32)
    first = len(plan.pieces)
    if source["kind"] == "open":
        districts = _bake_cells(source, parts, faces, lights, origin, plan, surfaces)
    else:
        seen = _seen_from_outside(parts, origin, tool, plan.folder / "seen", source["id"])
        block = _split(parts, seen, source.get("rooms", True))
        block.update(id=source["id"], faces=faces, lights=lights, loose=source.get("loose", []))
        districts = [_bake_block(block, origin, plan, surfaces)]
    plan.assign_packs(first, source["id"])
    print(f"{source['id']}: {len(districts)} districts, {len(plan.pieces) - first} pieces")
    return districts


def _load(raw, name):
    """The source's mesh parts in world metres, its solid triangles and its lights."""
    meta = json.loads((raw / f"{name}.json").read_text())
    blob = np.memmap(raw / f"{name}.bin", dtype=np.uint8, mode="r")
    parts = [
        _part(blob, group, surface) for group in meta["groups"] for surface in group["surfaces"]
    ]
    faces = [np.zeros((0, 3))]
    for shape in meta["shapes"]:
        turn, shift = _transform(shape["transform"])
        faces.append(_read(blob, shape["faces"], 3).astype(np.float64) @ turn.T + shift)
    return parts, np.vstack(faces), meta["lights"]


def _read(blob, span, width, kind="<f4"):
    return np.frombuffer(blob[span[0]:span[0] + span[1]], dtype=kind).reshape(-1, width)


def _part(blob, group, surface):
    turn, shift = _transform(group["transform"])
    position = _read(blob, surface["position"], 3).astype(np.float64) @ turn.T + shift
    rows = np.zeros((len(position), meshes.ROW_WIDTH), dtype=np.float32)
    rows[:, meshes.NORMAL] = _read(blob, surface["normal"], 3) @ turn.T
    rows[:, meshes.COLOUR] = _read(blob, surface["colour"], 4) if "colour" in surface else 1.0
    if "tangent" in surface:
        tangents = _read(blob, surface["tangent"], 4)
        rows[:, meshes.TANGENT][:, :3] = tangents[:, :3] @ turn.T
        rows[:, meshes.TANGENT][:, 3] = tangents[:, 3]
    if "uv" in surface:
        rows[:, meshes.UV] = _read(blob, surface["uv"], 2)
    index = _read(blob, surface["index"], 1, "<i4").reshape(-1).astype(np.uint32)
    return {
        "group": group["name"], "finish": surface["surface"], "position": position,
        "mesh": (rows, index),
    }


def _transform(numbers):
    numbers = np.array(numbers, dtype=np.float64)
    return numbers[:9].reshape(3, 3), numbers[9:]


def _recentre(parts, lights):
    """Moves parts and lights to metres from the middle of the source; returns that middle."""
    origin = _middle(np.vstack([part["position"] for part in parts]))
    for part in parts:
        part["mesh"][0][:, meshes.POSITION] = part.pop("position") - origin
    for light in lights:
        light["position"] = [float(x) for x in np.array(light["position"]) - origin]
    return origin


def _seen_from_outside(parts, origin, tool, cache, name):
    """For each part, which of its triangles a sight line from outside the source reaches."""
    corners = np.vstack([_corners(part["mesh"]).reshape(-1, 9) for part in parts]).astype("<f4")
    cache.mkdir(exist_ok=True)
    answer = cache / f"{name}.bin"
    if not answer.exists() or answer.stat().st_size != len(corners):
        question = cache / f"{name}.in"
        with open(question, "wb") as file:
            file.write(np.uint32(len(corners)).tobytes())
            file.write((origin / np.linalg.norm(origin)).astype("<f4").tobytes())
            file.write(corners.tobytes())
        subprocess.run([str(tool), str(question), str(answer)], check=True)
        question.unlink()
    seen = np.fromfile(answer, dtype=np.uint8).astype(bool)
    ends = np.cumsum([meshes.triangle_count(part["mesh"]) for part in parts])
    return np.split(seen, ends[:-1])


def _corners(mesh):
    rows, index = mesh
    return rows[:, meshes.POSITION][index]


def _split(parts, seen, keeps_rooms):
    """A building's parts as what shows from outside and, group by group, what does not."""
    outside = []
    rooms = {}
    for part, mask in zip(parts, seen, strict=True):
        if mask.any():
            outside.append({**part, "mesh": meshes.pick(part["mesh"], mask)})
        if keeps_rooms and not mask.all():
            inner = {**part, "mesh": meshes.pick(part["mesh"], ~mask)}
            rooms.setdefault(part["group"], []).append(inner)
    return {"outside": outside, "rooms": list(rooms.values())}


def _bake_cells(source, parts, faces, lights, origin, plan, surfaces):
    """Open ground: one district for each square cell that holds any of it."""
    cells = _cell_layout(parts, faces, lights, _ground_axes(origin), source["cell"])
    districts = []
    for number, cell in enumerate(_occupied(cells["parts"])):
        block = _cell_block(cell, cells, parts, faces, lights)
        block.update(id=f"{source['id']}_c{number:02d}", loose=source.get("loose", []))
        districts.append(_bake_block(block, origin, plan, surfaces))
    return districts


def _ground_axes(origin):
    up = origin / np.linalg.norm(origin)
    east = np.cross([0.0, 1.0, 0.0], up)
    east /= np.linalg.norm(east)
    return np.stack([east, np.cross(up, east)])


def _cell_layout(parts, faces, lights, axes, size):
    """The cell of each part's triangles, of each solid triangle and of each light."""
    points = np.array([light["position"] for light in lights]).reshape(-1, 3)
    return {
        "parts": [_cells(_corners(part["mesh"])[::3], axes, size) for part in parts],
        "faces": _cells(faces[::3], axes, size),
        "lights": _cells(points, axes, size),
    }


def _cells(points, axes, size):
    """The cell of each point; the middle of the source is the middle of a cell."""
    return np.floor(points @ axes.T / size + 0.5).astype(np.int64)


def _occupied(part_cells):
    return sorted({tuple(cell) for cells in part_cells for cell in np.unique(cells, axis=0)})


def _cell_block(cell, cells, parts, faces, lights):
    in_cell = (cells["faces"] == cell).all(axis=1)
    outside = []
    for part, part_cells in zip(parts, cells["parts"], strict=True):
        inside = (part_cells == cell).all(axis=1)
        if inside.any():
            outside.append({**part, "mesh": meshes.pick(part["mesh"], inside)})
    return {
        "outside": outside, "rooms": [],
        "faces": faces.reshape(-1, 3, 3)[in_cell].reshape(-1, 3),
        "lights": [
            light for light, at in zip(lights, cells["lights"], strict=True) if tuple(at) == cell
        ],
    }


def _bake_block(block, origin, plan, surfaces):
    """Stores a district's pieces and returns its entry for the index."""
    outside = block["outside"]
    name = block["id"]
    entry = {
        "id": name, "box": _box(outside, origin),
        "outline": plan.piece(f"{name}_outline", origin, [_outline(outside, surfaces)]),
        "mid": plan.piece(f"{name}_mid", origin, _mid_surfaces(outside, surfaces, block["loose"])),
        "solid": plan.piece(f"{name}_solid", origin, faces=block["faces"]),
        "near": _near_pieces(name, outside, origin, plan, surfaces),
        "rooms": [],
    }
    for number, room in enumerate(block["rooms"]):
        piece = plan.piece(f"{name}_room{number:02d}", origin, _full_surfaces(room, surfaces))
        entry["rooms"].append({"piece": piece, "box": _box(room, origin)})
    _place_lights(block["lights"], origin, entry)
    return entry


def _outline(parts, surfaces):
    """One small mesh of the whole outside, each finish reduced to a colour on its vertices."""
    tinted = []
    for part in parts:
        finish = surfaces["surfaces"][part["finish"]]
        if finish["values"].get("transparency") == ALPHA_SCISSOR:
            continue
        rows, index = part["mesh"]
        rows = rows.copy()
        rows[:, meshes.COLOUR][:, :3] *= _finish_colour(finish, surfaces["textures"])
        tinted.append((rows, index))
    return OUTLINE_FINISH, meshes.outline(meshes.join(tinted), OUTLINE_ERROR), ("colour",)


def _finish_colour(finish, textures):
    shade = finish["values"].get("albedo_color", district_plan.WHITE_COLOUR)
    colour = district_plan.colour(shade)[:3]
    albedo = finish["textures"].get("albedo_texture")
    if albedo is not None:
        colour = colour * np.array(textures[albedo]["colour"][:3])
    return colour.astype(np.float32)


def _by_finish(parts):
    groups = {}
    for part in parts:
        groups.setdefault(part["finish"], []).append(part["mesh"])
    return groups


def _mid_surfaces(parts, surfaces, loose):
    """The outside simplified; groups whose name holds a loose word are thinned instead."""
    out = []
    for is_growth in (False, True):
        chosen = [part for part in parts if _is_loose(part, loose) == is_growth]
        for finish, group in _by_finish(chosen).items():
            record = surfaces["surfaces"][finish]
            mesh = _reduced(meshes.join(group), record, is_growth)
            out.append((finish + MID_SUFFIX, meshes.ordered(mesh), _columns(record, False)))
    return out


def _is_loose(part, loose):
    return any(word in part["group"] for word in loose)


def _reduced(mesh, finish, is_growth):
    if not is_growth:
        return meshes.simplify(mesh, MID_ERROR)
    if finish["values"].get("transparency") == ALPHA_SCISSOR:
        return meshes.sparse(mesh, CARD_SHARE)
    return meshes.thinned(mesh, LOOSE_SHARE)


def _full_surfaces(parts, surfaces):
    out = []
    for finish, group in _by_finish(parts).items():
        mesh = meshes.ordered(meshes.weld(meshes.join(group)))
        out.append((finish, mesh, _columns(surfaces["surfaces"][finish], True)))
    return out


def _columns(finish, is_full):
    """What a surface stores beside positions and normals. Tangents let it be packed small."""
    columns = ["colour", "tangent"]
    if finish["textures"]:
        columns.append("uv")
    if is_full and "normal_texture" in finish["textures"]:
        columns.append("relief")
    return tuple(columns)


def _near_pieces(name, outside, origin, plan, surfaces):
    """The full outside, group after group, in pieces small enough to load without a stall."""
    by_group = {}
    for part in outside:
        by_group.setdefault(part["group"], []).append(part)
    batches = [[]]
    weight = 0
    for group in by_group.values():
        if weight >= NEAR_PIECE_BYTES:
            batches.append([])
            weight = 0
        batches[-1] += group
        weight += sum(_weight(part["mesh"]) for part in group)
    stored = [
        plan.piece(f"{name}_near{number:02d}", origin, _full_surfaces(batch, surfaces))
        for number, batch in enumerate(batches)
    ]
    return [piece for piece in stored if piece is not None]


def _weight(mesh):
    return len(mesh[0]) * VERTEX_BYTES + len(mesh[1]) * INDEX_BYTES


def _place_lights(lights, origin, entry):
    """Gives each light to the room it stands in or nearest to, else to the outside."""
    for light in lights:
        piece = _light_home(origin + np.array(light["position"]), entry)
        if piece is not None:
            piece["lights"].append(light)


def _light_home(at, entry):
    rooms = entry["rooms"]
    if rooms:
        gaps = [_gap(at, room["box"]) for room in rooms]
        return rooms[int(np.argmin(gaps))]["piece"]
    return entry["near"][0] if entry["near"] else None


def _gap(point, box):
    """Metres from a point to a box; 0 inside it."""
    along = box["axes"] @ (point - box["centre"])
    return float(np.linalg.norm(np.maximum(np.abs(along) - box["half"], 0.0)))


def _middle(points):
    return (points.min(axis=0) + points.max(axis=0)) / 2


def _box(parts, origin):
    """The upright box that fits the parts most tightly: its centre, its axes and half its sides."""
    points = np.vstack([part["mesh"][0][:, meshes.POSITION] for part in parts]).astype(np.float64)
    up = origin + _middle(points)
    up /= np.linalg.norm(up)
    flat = points - np.outer(points @ up, up)
    spread = np.cov(flat[:: max(1, len(flat) // BOX_SAMPLES)].T)
    longest = np.linalg.eigh(spread)[1][:, -1]
    longest -= up * (longest @ up)
    longest /= np.linalg.norm(longest)
    axes = np.stack([longest, up, np.cross(longest, up)])
    along = points @ axes.T
    low, high = along.min(axis=0), along.max(axis=0)
    return {"centre": origin + axes.T @ ((low + high) / 2), "axes": axes, "half": (high - low) / 2}


if __name__ == "__main__":
    main()
