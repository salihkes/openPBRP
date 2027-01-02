"""Tests the warning for a visitor's pack that is older than the game it was built from."""

import hashlib
import json
import struct
import tempfile
import unittest
from pathlib import Path

from tools.build import visitor_sources


def pack_of(files):
    """Test data: a pack file holding these files, path -> bytes, as the engine writes one."""
    body = b"".join(files.values())
    directory = struct.pack("<I", len(files))
    offset = 0
    for path, content in files.items():
        name = f"res://{path}".encode()
        name += b"\0" * (-len(name) % 4)
        directory += struct.pack("<I", len(name)) + name + struct.pack("<QQ", offset, len(content))
        directory += bytes(16) + struct.pack("<I", 0)
        offset += len(content)
    header = struct.pack("<II", visitor_sources.MAGIC, visitor_sources.FORMAT) + bytes(12)
    header += struct.pack("<IQQ", 0, 40, 40 + len(body))
    return header + body + directory


class VisitorSourcesTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.project = Path(self.temp.name) / "game"
        (self.project / "source").mkdir(parents=True)
        (self.project / "life").mkdir()
        self.worn = b"a picture"
        sha = hashlib.sha256(self.worn).hexdigest()
        listed = {"files": {"res://life/worn.png": {"sha256": sha}}}
        self.files = {"source/host.gd": b"extends Node\n",
                      "source/assets.json": json.dumps(listed).encode()}
        for path, content in {**self.files, "life/worn.png": self.worn}.items():
            (self.project / path).write_bytes(content)
        self.pack = Path(self.temp.name) / "bodies.pck"
        self.pack.write_bytes(pack_of(self.files))

    def test_a_pack_reads_back_as_it_was_written(self):
        self.assertEqual(visitor_sources.files_of(self.pack), self.files)
        other = Path(self.temp.name) / "none.pck"
        other.write_bytes(b"not a pack at all, whatever its name says")
        self.assertEqual(visitor_sources.files_of(other), {})

    def test_a_pack_that_is_what_the_project_has_says_nothing(self):
        self.assertEqual(visitor_sources.differences(self.pack, self.project), [])

    def test_every_way_of_being_older_is_said(self):
        (self.project / "source/host.gd").write_bytes(b"extends Node3D\n")
        (self.project / "life/worn.png").write_bytes(b"another picture")
        said = visitor_sources.differences(self.pack, self.project)
        self.assertEqual(len(said), 2)
        self.assertIn("source/host.gd: changed in the project", said)
        listed = "life/worn.png: listed to come by itself"
        self.assertTrue(any(line.startswith(listed) for line in said))
        (self.project / "source/host.gd").unlink()
        (self.project / "life/worn.png").unlink()
        said = visitor_sources.differences(self.pack, self.project)
        paths = [line.partition(":")[0] for line in said]
        self.assertEqual(paths, ["source/host.gd", "life/worn.png"])
        self.assertTrue(all("no longer has it" in line for line in said))


if __name__ == "__main__":
    unittest.main()
