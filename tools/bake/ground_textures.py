#!/usr/bin/env python3
"""Bakes the Earth pack's ground images from game/materials of the owner's Planet8_1 project."""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GROUND = ROOT / "client" / "content" / "earth" / "ground"
SIZE = 512
# Layers of each image, left to right, as files under the materials folder.
# The ground shader names the layers by these positions.
LAYERS = {
    "colours.png": [
        "yoshino_park/park_grass_albedo.png",
        "yoshino_park/park_gravel_albedo.png",
        "utopia/utopia_hill_rock_albedo.png",
        "alaiye/textures/alaiye_beach_sand_color.jpg",
        "alaiye/textures/alaiye_wet_sand_color.jpg",
    ],
    "bumps.png": [
        "yoshino_park/park_grass_normal.png",
        "utopia/utopia_hill_rock_normal.png",
        "alaiye/textures/alaiye_beach_sand_normal.jpg",
    ],
}
CREDIT = """
Ground detail textures (client/content/earth/ground): resampled to 512 x 512 layers
from the owner's generated materials. Grass, its normal map and gravel were written
by source/yoshino_park_materials.py from procedural noise blended with Poly Haven
scans (Grass Ground; Gravel Stones by Amal Kumar). Rock and its normal map are fully
procedural, from source/utopia/utopia_materials.py. Dry beach sand and its normal map
are the Poly Haven scan "dense_sand", recoloured by the owner's material pipeline to
a measured sand colour; wet sand is the Poly Haven scan "damp_beach_sand_02",
recoloured likewise. Poly Haven assets are CC0 1.0, https://polyhaven.com/.
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("materials", type=Path, help="the game/materials folder of Planet8_1")
    args = parser.parse_args()
    GROUND.mkdir(parents=True, exist_ok=True)
    for name, sources in LAYERS.items():
        strip = Image.new("RGB", (SIZE * len(sources), SIZE))
        for layer, source in enumerate(sources):
            image = Image.open(args.materials / source).convert("RGB")
            strip.paste(resampled(image), (layer * SIZE, 0))
        strip.save(GROUND / name, optimize=True)
        print("%s: %d layers, %d bytes" % (name, len(sources), (GROUND / name).stat().st_size))


def resampled(image):
    """Scales a tiling image down without opening a seam at its edges."""
    if image.size == (SIZE, SIZE):
        return image
    tiled = Image.fromarray(np.tile(np.asarray(image), (3, 3, 1)))
    small = tiled.resize((SIZE * 3, SIZE * 3), Image.LANCZOS)
    return small.crop((SIZE, SIZE, SIZE * 2, SIZE * 2))


if __name__ == "__main__":
    main()
