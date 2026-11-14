import math
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest

import export_model


MODEL = """\
// Test smoothing, winding and ignored textures.
NVERTS 4
NFACES 3
VERTEX
0, 0, 0
1, 0, 0
0, 1, 0
0, 0, 2
FACES
1, 127, 127, 0, 0, 1, 3, 0, 1, 2
1, 127, 127, 0, 1, 0, 3, 0, 3, 1
2, 127, 127, 0, 0, 1, 3, 0, 2, 1
TEXTURES
ignored
ignored
ignored
END
"""


class ExportModelTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name) / "model.dat"
        self.path.write_text(MODEL, encoding="utf-8")

    def test_smoothing_groups_area_weights_and_winding(self):
        vertices, faces = export_model.parse_dat(self.path)
        positions, normals, triangles = export_model.build_mesh(vertices, faces)
        self.assertEqual(len(positions), 7)
        self.assertEqual(triangles, [(0, 1, 2), (0, 3, 1), (4, 5, 6)])
        self.assertEqual([positions[i] for i in triangles[2]],
                         [vertices[0], vertices[1], vertices[2]])
        for actual, expected in zip(normals[0], (0, 2 / math.sqrt(5), 1 / math.sqrt(5))):
            self.assertAlmostEqual(actual, expected)
        self.assertEqual(normals[4], (0, 0, 1))

    def test_binary_and_offset_report(self):
        output = Path(self.temp.name) / "mesh.bin"
        result = subprocess.run(
            [sys.executable, str(Path(export_model.__file__)), str(self.path), "-o", str(output)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        data = output.read_bytes()
        self.assertEqual(len(data), 216)
        self.assertEqual(struct.unpack_from("<I", data, 0), (7,))
        self.assertEqual(struct.unpack_from("<3f", data, 4), (0, 0, 0))
        self.assertEqual(struct.unpack_from("<I", data, 88), (7,))
        self.assertAlmostEqual(struct.unpack_from("<3f", data, 92)[1], 2 / math.sqrt(5))
        self.assertEqual(struct.unpack_from("<I", data, 176), (3,))
        self.assertEqual(struct.unpack_from("<3I", data, 204), (4, 5, 6))
        report = output.with_suffix(".offsets.txt").read_text(encoding="utf-8")
        self.assertIn("normals: count at 0x0058 (88)", report)
        self.assertIn("triangles: count at 0x00B0 (176)", report)
        self.assertIn("Total: 216 bytes", report)

    def test_rejects_bad_indices_and_nontriangles(self):
        for old, new, message in (
            ("3, 0, 1, 2", "3, 0, 1, 4", "out of range"),
            ("3, 0, 1, 2", "4, 0, 1, 2, 3", "triangular"),
            ("0, 0, 1, 3, 0, 1, 2", "0, 0, 0, 3, 0, 1, 2", "face normal"),
        ):
            with self.subTest(message=message):
                self.path.write_text(MODEL.replace(old, new, 1), encoding="utf-8")
                with self.assertRaisesRegex(ValueError, message):
                    export_model.parse_dat(self.path)

    def test_cli_rejects_overwriting_input(self):
        result = subprocess.run(
            [sys.executable, str(Path(export_model.__file__)), str(self.path), "-o", str(self.path)],
            capture_output=True, text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.path.read_text(encoding="utf-8"), MODEL)


if __name__ == "__main__":
    unittest.main()
