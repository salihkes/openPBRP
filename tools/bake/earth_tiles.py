#!/usr/bin/env python3
"""Cuts the equirectangular Earth atlas into the cube-face tile pyramid the game streams."""

import argparse
import hashlib
import io
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image

from ground_textures import CREDIT as GROUND_CREDIT

ROOT = Path(__file__).resolve().parents[2]
CONTENT = ROOT / "client" / "content" / "earth"
BLOBS = ROOT / "server" / "assets" / "blobs"
SOURCES = Path(__file__).resolve().parent / "sources" / "earth"

TILE = 128
BORDER = 1
LEVELS = 4
HEIGHT_MIN = -12000.0
HEIGHT_MAX = 9000.0
HEIGHT_REFERENCE = 9000.0
HEIGHT_STEPS = 65535.0
COLOUR_QUALITY = 90
GLOBE_SIZE = (1024, 512)

SEA_CELLS = 128
LAKE_CELLS = 512
LAKE_BLUR_PIXELS = 2.0
LAKE_BED_METRES = 60.0
LAKE_BANK_METRES = 10.0
LEVEL_SPREAD_PIXELS = 8

# Unit cube point of each face: column 0 follows u, column 1 follows v, column 2 is the face normal.
FACES = np.array([
    [[0, 0, -1], [0, -1, 0], [1, 0, 0]],
    [[0, 0, 1], [0, -1, 0], [-1, 0, 0]],
    [[1, 0, 0], [0, 0, 1], [0, 1, 0]],
    [[1, 0, 0], [0, 0, -1], [0, -1, 0]],
    [[1, 0, 0], [0, -1, 0], [0, 0, 1]],
    [[-1, 0, 0], [0, -1, 0], [0, 0, -1]],
], dtype=np.float64)


def main():
    args = arguments()
    atlas = load_atlas(args.atlas)
    condition_lakes(atlas)
    sea = open_sea(atlas)
    previous = old_blobs()
    BLOBS.mkdir(parents=True, exist_ok=True)
    CONTENT.mkdir(parents=True, exist_ok=True)
    tiles, sizes = bake_pyramid(atlas)
    write_json(CONTENT / "tiles.json", index(tiles))
    write_json(CONTENT / "water.json", water(atlas, sea))
    write_globe(args.atlas)
    write_attribution(args.atlas)
    remove_stale(previous, tiles)
    report(sizes)


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("atlas", type=Path, nargs="?", default=SOURCES,
                        help="folder holding heightmap.png, surface.png, colormap.jpg, "
                        "water_level.png and ATTRIBUTION.txt (default: %(default)s)")
    return parser.parse_args()


def load_atlas(folder):
    Image.MAX_IMAGE_PIXELS = None
    raw = np.asarray(Image.open(folder / "heightmap.png")).astype(np.float64)
    surface = np.asarray(Image.open(folder / "surface.png").convert("RGBA"))
    lakes = np.asarray(Image.open(folder / "water_level.png").convert("RGBA")).astype(np.float64)
    colour = np.asarray(Image.open(folder / "colormap.jpg").convert("RGB")).astype(np.float64)
    return {
        "height": metres(raw),
        "cover": surface[..., 2].astype(np.float64),
        "colour": colour,
        "lake": lakes[..., 2] > 127.0,
        "lake_level": metres(lakes[..., 0] * 256.0 + lakes[..., 1]),
    }


def metres(steps):
    return steps / HEIGHT_STEPS * (HEIGHT_MAX - HEIGHT_MIN) + HEIGHT_MIN


def steps(height):
    scaled = (height - HEIGHT_MIN) / (HEIGHT_MAX - HEIGHT_MIN) * HEIGHT_STEPS
    return np.clip(np.rint(scaled), 0, HEIGHT_STEPS).astype(np.uint16)


def condition_lakes(atlas):
    """Gives every lake a bed below its level and a bank above it, so its outline is its mask."""
    level = spread_level(atlas["lake"], atlas["lake_level"])
    share = blur(atlas["lake"].astype(np.float64), LAKE_BLUR_PIXELS)
    height = atlas["height"]
    inside = share >= 0.5
    bed = level - LAKE_BED_METRES * smoothstep(0.5, 1.0, share)
    bank = level + LAKE_BANK_METRES * smoothstep(0.0, 0.2, share) * smoothstep(0.5, 0.3, share)
    near = (share > 0.0) & np.isfinite(level)
    height[near & inside] = np.minimum(height, bed)[near & inside]
    height[near & ~inside] = np.maximum(height, bank)[near & ~inside]
    atlas["lake"] = near & inside
    atlas["lake_level"] = np.where(np.isfinite(level), level, 0.0)


def spread_level(lake, level):
    """Carries each lake's level a few pixels past its shore."""
    out = np.where(lake, level, -np.inf)
    for _ in range(LEVEL_SPREAD_PIXELS):
        grown = out.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            grown = np.maximum(grown, shifted(out, dy, dx))
        out = np.where(np.isfinite(out), out, grown)
    return np.where(np.isfinite(out), out, np.nan)


def shifted(grid, dy, dx):
    moved = np.roll(grid, dx, axis=1)
    if dy == 0:
        return moved
    moved = np.roll(moved, dy, axis=0)
    edge = 0 if dy > 0 else -1
    moved[edge, :] = grid[edge, :]
    return moved


def blur(grid, sigma):
    radius = int(math.ceil(sigma * 3.0))
    taps = np.exp(-0.5 * (np.arange(-radius, radius + 1) / sigma) ** 2)
    taps /= taps.sum()
    wide = sum(w * np.roll(grid, k - radius, axis=1) for k, w in enumerate(taps))
    padded = np.pad(wide, ((radius, radius), (0, 0)), mode="edge")
    rows = grid.shape[0]
    return sum(w * padded[k:k + rows, :] for k, w in enumerate(taps))


def smoothstep(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def open_sea(atlas):
    """Ground below the datum that reaches open sea; closed basins stay dry."""
    below = atlas["height"] < 0.0
    open_water = (atlas["cover"] >= 254.0) & ~atlas["lake"] & below
    labels, parent = label_runs(below)
    wet = np.zeros(len(parent), dtype=bool)
    wet[np.unique(labels[open_water])] = True
    roots = np.array([find(parent, i) for i in range(len(parent))])
    wet_root = np.zeros(len(parent), dtype=bool)
    wet_root[roots[wet]] = True
    return below & wet_root[roots[labels]]


def label_runs(mask):
    """Row-run connected components, joined across the date line. Label 0 is 'not in mask'."""
    rows, columns = mask.shape
    labels = np.zeros(mask.shape, dtype=np.int64)
    parent = [0]
    above = []
    for y in range(rows):
        edges = np.flatnonzero(np.diff(np.concatenate(([0], mask[y].view(np.int8), [0]))))
        runs = []
        for start, end in zip(edges[0::2], edges[1::2], strict=True):
            parent.append(len(parent))
            runs.append((int(start), int(end), len(parent) - 1))
            labels[y, start:end] = len(parent) - 1
        if runs and runs[0][0] == 0 and runs[-1][1] == columns:
            union(parent, runs[0][2], runs[-1][2])
        join_rows(parent, above, runs)
        above = runs
    return labels, parent


def join_rows(parent, above, runs):
    i = 0
    for start, end, label in runs:
        while i < len(above) and above[i][1] < start:
            i += 1
        j = i
        while j < len(above) and above[j][0] <= end:
            union(parent, label, above[j][2])
            j += 1


def find(parent, i):
    while parent[i] != i:
        parent[i] = parent[parent[i]]
        i = parent[i]
    return i


def union(parent, a, b):
    a, b = find(parent, a), find(parent, b)
    if a != b:
        parent[max(a, b)] = min(a, b)


def bake_pyramid(atlas):
    tiles = {}
    sizes = [[0, 0] for _ in range(LEVELS)]
    for level in range(LEVELS):
        layers = reduced(atlas, 2 ** (LEVELS - 1 - level))
        for face in range(6):
            grid = face_grid(layers, face, TILE * 2 ** level)
            bake_face(grid, face, level, tiles, sizes[level])
        print("level %d: %d tiles" % (level, 6 * 4 ** level), flush=True)
    return tiles, sizes


def bake_face(grid, face, level, tiles, sizes):
    """Writes one face's tiles at one level, adding them to the index and the byte counts."""
    for key, entry, bytes_written in cut_tiles(grid, face, level):
        tiles[key] = entry
        sizes[0] += bytes_written[0]
        sizes[1] += bytes_written[1]


def reduced(atlas, factor):
    """The atlas averaged down so one pixel matches one tile sample at this level."""
    out = {}
    for name in ("height", "cover", "colour"):
        grid = atlas[name]
        rows, columns = grid.shape[0] // factor, grid.shape[1] // factor
        shape = (rows, factor, columns, factor) + grid.shape[2:]
        out[name] = grid.reshape(shape).mean(axis=(1, 3))
    return out


def face_grid(layers, face, intervals):
    """Samples the atlas at every node of a face, with a border ring past the face's edge."""
    offsets = (np.arange(-BORDER, intervals + BORDER + 1) / intervals) * 2.0 - 1.0
    direction = directions(face, offsets, offsets)
    u, v = atlas_uv(direction)
    return {name: bilinear(grid, u, v) for name, grid in layers.items()}


def directions(face, s, t):
    """Unit directions of an equal-angle cube face; s runs along columns, t along rows."""
    a = np.tan(s * (math.pi / 4.0))[None, :, None]
    b = np.tan(t * (math.pi / 4.0))[:, None, None]
    point = FACES[face][0] * a + FACES[face][1] * b + FACES[face][2]
    return point / np.linalg.norm(point, axis=-1, keepdims=True)


def atlas_uv(direction):
    longitude = np.arctan2(direction[..., 0], direction[..., 2])
    latitude = np.arcsin(np.clip(direction[..., 1], -1.0, 1.0))
    return longitude / math.tau + 0.5, 0.5 - latitude / math.pi


def bilinear(grid, u, v):
    rows, columns = grid.shape[:2]
    x = u * columns - 0.5
    y = np.clip(v * rows - 0.5, 0.0, rows - 1.0)
    x0 = np.floor(x).astype(np.int64)
    y0 = np.minimum(np.floor(y).astype(np.int64), rows - 2)
    fx, fy = per_channel(grid, x - x0), per_channel(grid, y - y0)
    top = along_row(grid, y0, x0, fx)
    bottom = along_row(grid, y0 + 1, x0, fx)
    return top * (1.0 - fy) + bottom * fy


def per_channel(grid, share):
    return share[..., None] if grid.ndim == 3 else share


def along_row(grid, y, x0, fx):
    """One row's value between two neighbouring columns, wrapping round the date line."""
    columns = grid.shape[1]
    left, right = x0 % columns, (x0 + 1) % columns
    return grid[y, left] * (1.0 - fx) + grid[y, right] * fx


def cut_tiles(grid, face, level):
    height = steps(grid["height"])
    cover = np.clip(np.rint(grid["cover"]), 0, 255).astype(np.uint8)
    colour = np.clip(np.rint(grid["colour"]), 0, 255).astype(np.uint8)
    side = TILE + 2 * BORDER + 1
    for y in range(2 ** level):
        for x in range(2 ** level):
            window = (slice(y * TILE, y * TILE + side), slice(x * TILE, x * TILE + side))
            entry, sizes = store_tile(height[window], cover[window], colour[window])
            yield "%d/%d/%d/%d" % (face, level, x, y), entry, sizes


def store_tile(height, cover, colour):
    """Writes one tile's two blobs; returns its index entry and the bytes of each blob."""
    packed = np.dstack([height & 255, height >> 8, cover])
    height_bytes = png(packed.astype(np.uint8))
    colour_bytes = webp(colour)
    entry = [store(height_bytes, "png"), store(colour_bytes, "webp"),
             int(height.min()), int(height.max())]
    return entry, (len(height_bytes), len(colour_bytes))


def png(pixels):
    out = io.BytesIO()
    Image.fromarray(pixels, "RGB").save(out, "PNG", optimize=True, compress_level=9)
    return out.getvalue()


def webp(pixels):
    out = io.BytesIO()
    Image.fromarray(pixels, "RGB").save(out, "WEBP", quality=COLOUR_QUALITY, method=6)
    return out.getvalue()


def store(data, extension):
    sha = hashlib.sha256(data).hexdigest()
    (BLOBS / ("%s.%s" % (sha, extension))).write_bytes(data)
    return sha


def index(tiles):
    return {
        "version": 1,
        "mapping": "equal_angle_cube",
        "tile_size": TILE,
        "border": BORDER,
        "levels": LEVELS,
        "height": {
            "extension": "png",
            "encoding": "red = low byte, green = high byte, blue = water cover",
            "min_metres": HEIGHT_MIN,
            "max_metres": HEIGHT_MAX,
            "reference_metres": HEIGHT_REFERENCE,
        },
        "colour": {"extension": "webp"},
        "tile_fields": ["height_sha256", "colour_sha256", "lowest", "highest"],
        "tiles": tiles,
    }


def water(atlas, sea):
    return {
        "version": 1,
        "sea_cells": SEA_CELLS,
        "sea": [sea_rows(sea, face) for face in range(6)],
        "lake_cells": LAKE_CELLS,
        "lake_fields": ["row", "first_column", "count", "level_metres"],
        "lakes": [lake_runs(atlas, face) for face in range(6)],
    }


def sea_rows(sea, face):
    """One hexadecimal string per row of cells; a set bit means the sea reaches that cell."""
    wet = cell_any(sea.astype(np.float64), face, SEA_CELLS, 8) > 0.0
    rows = []
    for row in wet:
        bits = 0
        for column in np.flatnonzero(row):
            bits |= 1 << int(column)
        rows.append("%0*x" % (SEA_CELLS // 4, bits))
    return rows


def cell_any(grid, face, cells, samples):
    """The largest value of grid found in each cell of a face, cells grown by one sample."""
    count = cells * samples
    offsets = ((np.arange(count) + 0.5) / count) * 2.0 - 1.0
    u, v = atlas_uv(directions(face, offsets, offsets))
    hits = nearest(grid, u, v)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        hits = np.maximum(hits, nearest(grid, u + dx / grid.shape[1], v + dy / grid.shape[0]))
    return hits.reshape(cells, samples, cells, samples).max(axis=(1, 3))


def nearest(grid, u, v):
    rows, columns = grid.shape
    x = np.floor(u * columns).astype(np.int64) % columns
    y = np.clip(np.floor(v * rows).astype(np.int64), 0, rows - 1)
    return grid[y, x]


def lake_runs(atlas, face):
    lake = atlas["lake"].astype(np.float64)
    level = np.where(atlas["lake"], atlas["lake_level"] - HEIGHT_MIN, 0.0)
    wet = cell_any(lake, face, LAKE_CELLS, 4) > 0.0
    levels = cell_any(level, face, LAKE_CELLS, 4) + HEIGHT_MIN
    runs = []
    for row in range(LAKE_CELLS):
        columns = np.flatnonzero(wet[row])
        for group in np.split(columns, np.flatnonzero(np.diff(columns) > 1) + 1):
            runs.extend(level_runs(row, group, levels[row]))
    return runs


def level_runs(row, columns, levels):
    """Splits one run of neighbouring lake cells wherever the level changes."""
    runs = []
    for column in columns:
        level = round(float(levels[column]), 1)
        if runs and runs[-1][3] == level and runs[-1][1] + runs[-1][2] == column:
            runs[-1][2] += 1
        else:
            runs.append([row, int(column), 1, level])
    return runs


def write_globe(folder):
    globe = Image.open(folder / "colormap.jpg").convert("RGB").resize(GLOBE_SIZE, Image.LANCZOS)
    globe.save(CONTENT / "globe.jpg", "JPEG", quality=88, optimize=True)


def write_attribution(folder):
    """The atlas's own attribution, then the credit for the ground textures beside the tiles."""
    text = (folder / "ATTRIBUTION.txt").read_text()
    (CONTENT / "ATTRIBUTION.txt").write_text(text + GROUND_CREDIT)


def write_json(path, value):
    path.write_text(json.dumps(value, separators=(",", ":")) + "\n")


def old_blobs():
    path = CONTENT / "tiles.json"
    if not path.exists():
        return set()
    listed = json.loads(path.read_text())
    names = set()
    for entry in listed.get("tiles", {}).values():
        names.add("%s.%s" % (entry[0], listed["height"]["extension"]))
        names.add("%s.%s" % (entry[1], listed["colour"]["extension"]))
    return names


def remove_stale(previous, tiles):
    current = set()
    for entry in tiles.values():
        current.add("%s.png" % entry[0])
        current.add("%s.webp" % entry[1])
    for name in previous - current:
        (BLOBS / name).unlink(missing_ok=True)


def report(sizes):
    total = 0
    for level, (height, colour) in enumerate(sizes):
        total += height + colour
        print("level %d: height %d bytes, colour %d bytes, together %d bytes"
              % (level, height, colour, height + colour))
    print("before a player can stand (level 0): %d bytes" % sum(sizes[0]))
    print("whole pyramid: %d bytes" % total)
    for name in ("tiles.json", "water.json", "globe.jpg"):
        print("%s: %d bytes" % (name, (CONTENT / name).stat().st_size))


if __name__ == "__main__":
    main()
