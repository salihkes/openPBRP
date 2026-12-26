"""Tests the pack compressor and the mesh cutting the district bake is built on."""

import contextlib
import importlib.util
import io
import os
import tempfile
import unittest
from pathlib import Path

from server.core.paths import ROOT

HAS_BROTLI = importlib.util.find_spec("brotli") is not None
HAS_MESHES = all(importlib.util.find_spec(name) for name in ("numpy", "meshoptimizer"))


def load_tool(folder, name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / folder / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@unittest.skipUnless(HAS_BROTLI, "brotli is not installed")
class CompressPacksTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tool = load_tool("build", "compress_packs")

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)

    def compress(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return self.tool.compress_all(self.folder)

    def test_copy_unpacks_to_the_pack(self):
        import brotli

        plain = b"a pack of meshes " * 4000
        (self.folder / "one.pck").write_bytes(plain)
        self.assertEqual(self.compress(), 1)
        packed = (self.folder / "one.pck.br").read_bytes()
        self.assertLess(len(packed), len(plain) // 10)
        self.assertEqual(brotli.decompress(packed), plain)

    def test_only_packs_without_a_copy_are_compressed(self):
        (self.folder / "one.pck").write_bytes(b"x" * 5000)
        (self.folder / "tile.png").write_bytes(b"y" * 5000)
        self.assertEqual(self.compress(), 1)
        self.assertFalse((self.folder / "tile.png.br").exists())
        self.assertEqual(self.compress(), 0)

    def test_no_copy_when_it_would_be_no_smaller(self):
        (self.folder / "noise.pck").write_bytes(os.urandom(4096))
        self.assertEqual(self.compress(), 0)
        self.assertFalse((self.folder / "noise.pck.br").exists())


@unittest.skipUnless(HAS_MESHES, "numpy and meshoptimizer are not installed")
class DistrictMeshesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import numpy

        cls.np = numpy
        cls.meshes = load_tool("bake", "district_meshes")

    def grid(self, cells):
        """A flat square of cells x cells quads facing up, every quad with its own corners."""
        np = self.np
        rows = []
        for x in range(cells):
            for z in range(cells):
                rows += [[x, 0, z], [x + 1, 0, z], [x + 1, 0, z + 1], [x, 0, z + 1]]
        table = np.zeros((len(rows), self.meshes.ROW_WIDTH), dtype=np.float32)
        table[:, self.meshes.POSITION] = rows
        table[:, self.meshes.NORMAL] = [0.0, 1.0, 0.0]
        table[:, self.meshes.COLOUR] = 1.0
        quads = np.arange(cells * cells, dtype=np.uint32)[:, None] * 4
        index = (quads + np.array([0, 1, 2, 0, 2, 3], dtype=np.uint32)).reshape(-1)
        return table, index

    def test_weld_shares_equal_corners(self):
        rows, index = self.meshes.weld(self.grid(4))
        self.assertEqual(len(rows), 25)
        self.assertEqual(len(index), 4 * 4 * 6)

    def test_pick_keeps_only_the_chosen_triangles(self):
        mesh = self.grid(2)
        keep = self.np.array([True, False] * 4)
        rows, index = self.meshes.pick(mesh, keep)
        self.assertEqual(self.meshes.triangle_count((rows, index)), 4)
        self.assertEqual(int(index.max()), len(rows) - 1)

    def test_join_keeps_every_triangle(self):
        joined = self.meshes.join([self.grid(2), self.meshes.empty(), self.grid(3)])
        self.assertEqual(self.meshes.triangle_count(joined), 8 + 18)
        self.assertEqual(int(joined[1].max()), len(joined[0]) - 1)

    def test_simplify_flattens_a_flat_square_and_keeps_its_size(self):
        np = self.np
        rows, index = self.meshes.simplify(self.grid(8), 0.01)
        self.assertLess(len(index) // 3, 8 * 8 * 2 // 4)
        positions = rows[:, self.meshes.POSITION]
        self.assertTrue(np.allclose(positions.min(axis=0), [0.0, 0.0, 0.0]))
        self.assertTrue(np.allclose(positions.max(axis=0), [8.0, 0.0, 8.0]))

    def test_outline_flattens_a_flat_square_and_faces_up(self):
        rows, index = self.meshes.outline(self.grid(16), 0.3)
        self.assertLess(len(index) // 3, 16 * 16 * 2 // 8)
        self.assertTrue((self.np.abs(rows[:, self.meshes.NORMAL][:, 1]) > 0.99).all())

    def test_sparse_keeps_about_its_share_in_whole_quads(self):
        rows, index = self.meshes.sparse(self.grid(40), 0.25)
        kept = len(index) // 3
        self.assertEqual(kept % 2, 0)
        self.assertTrue(600 < kept < 1000, kept)

    def test_thinned_keeps_about_its_share(self):
        mesh = self.meshes.weld(self.grid(40))
        rows, index = self.meshes.thinned(mesh, 0.25)
        self.assertLess(len(index) // 3, 40 * 40 * 2 * 0.3)
        self.assertGreater(len(index), 0)
