import math
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest

import export_model

try:
    from PIL import Image
except ImportError:
    Image = None


MODEL = """\
// Test smoothing, winding and texture seams.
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
image.png 2 4  0 0  1 0  0 4
image.png 2 4  0 0  0 2  2 0
image.png 2 4  0.5 2  1 3  1.5 4
END
"""


class ExportModelTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name) / "model.dat"
        self.path.write_text(MODEL, encoding="utf-8")

    def test_smoothing_groups_area_weights_and_winding(self):
        vertices, faces, textures = export_model.parse_dat(self.path)
        positions, normals, triangles = export_model.build_mesh(vertices, faces, textures, 8, 16)
        self.assertEqual(len(positions), 7)
        self.assertEqual([face[:3] for face in triangles], [(0, 1, 2), (0, 3, 1), (4, 5, 6)])
        self.assertEqual(triangles[0][3:], (0, 0, 4, 0, 0, 15))
        self.assertEqual(triangles[2][3:], (2, 8, 6, 15, 4, 12))
        self.assertEqual([positions[i] for i in triangles[2][:3]],
                         [vertices[0], vertices[1], vertices[2]])
        for actual, expected in zip(normals[0], (0, 2 / math.sqrt(5), 1 / math.sqrt(5))):
            self.assertAlmostEqual(actual, expected)
        self.assertEqual(normals[4], (0, 0, 1))

    def test_binary_and_offset_report(self):
        output = Path(self.temp.name) / "mesh.bin"
        result = subprocess.run(
            [sys.executable, str(Path(export_model.__file__)), str(self.path),
             "-o", str(output), "--texture-size", "8", "16"],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        data = output.read_bytes()
        self.assertEqual(len(data), 288)
        self.assertEqual(struct.unpack_from("<I", data, 0), (7,))
        self.assertEqual(struct.unpack_from("<3f", data, 4), (0, 0, 0))
        self.assertEqual(struct.unpack_from("<I", data, 88), (7,))
        self.assertAlmostEqual(struct.unpack_from("<3f", data, 92)[1], 2 / math.sqrt(5))
        self.assertEqual(struct.unpack_from("<I", data, 176), (3,))
        self.assertEqual(struct.unpack_from("<3I6f", data, 252), (4, 5, 6, 2, 8, 6, 15, 4, 12))
        report = output.with_suffix(".offsets.txt").read_text(encoding="utf-8")
        self.assertIn("normals: count at 0x0058 (88)", report)
        self.assertIn("triangles: count at 0x00B0 (176)", report)
        self.assertIn("stride 36", report)
        self.assertIn("Total: 288 bytes", report)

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
            [sys.executable, str(Path(export_model.__file__)), str(self.path),
             "-o", str(self.path), "--texture-size", "8", "16"],
            capture_output=True, text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.path.read_text(encoding="utf-8"), MODEL)

    def test_texture_export_preserves_rows_and_palette(self):
        if Image is None:
            self.skipTest("Pillow is required for texture export")
        image_path = Path(self.temp.name) / "image.png"
        image = Image.new("RGB", (3, 2))
        colors = [(255, 0, 0), (0, 255, 0), (0, 0, 255),
                  (10, 20, 30), (200, 150, 100), (0, 0, 0)]
        image.putdata(colors)
        image.save(image_path)
        width, height, pixels, palette = export_model.export_texture(image_path)
        self.assertEqual((width, height), (3, 2))
        self.assertEqual(len(pixels), 6)
        self.assertNotIn(0, pixels)
        self.assertEqual(len(palette), 1024)
        self.assertEqual(struct.unpack_from("<I", palette)[0], 0)
        decoded = []
        for index in pixels:
            color = struct.unpack_from("<I", palette, index * 4)[0]
            decoded.append(((color >> 16) & 255, (color >> 8) & 255, color & 255))
        self.assertEqual(decoded, colors)

    def test_texture_option_matches_explicit_dimensions(self):
        if Image is None:
            self.skipTest("Pillow is required for texture export")
        image_path = Path(self.temp.name) / "image.png"
        Image.new("RGB", (2, 2), (25, 50, 75)).save(image_path)
        output = Path(self.temp.name) / "mesh.bin"
        command = [sys.executable, str(Path(export_model.__file__)), str(self.path), "-o", str(output)]
        result = subprocess.run(command + ["--texture-size", "2", "2"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        original = output.read_bytes()
        result = subprocess.run(command + ["--texture", str(image_path)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(output.read_bytes(), original)
        self.assertEqual(len((output.parent / "mesh.texture.bin").read_bytes()), 4)
        self.assertEqual(len((output.parent / "mesh.palette.bin").read_bytes()), 1024)

    def test_rejects_invalid_texture_records(self):
        for old, new, message in (
            ("image.png 2 4  0 0", "image.png 0 4  0 0", "divisors"),
            ("image.png 2 4  0 0", "image.png 2 4  nan 0", "coordinates"),
            ("image.png 2 4  0 0", "image.png 2 4  3 0", "coordinates"),
            ("image.png 2 4  0 0", "other.png 2 4  0 0", "multiple textures"),
        ):
            with self.subTest(message=message):
                self.path.write_text(MODEL.replace(old, new, 1 if message != "multiple textures" else 2),
                                     encoding="utf-8")
                with self.assertRaisesRegex(ValueError, message):
                    export_model.parse_dat(self.path)

    def test_requires_texture_dimensions(self):
        result = subprocess.run(
            [sys.executable, str(Path(export_model.__file__)), str(self.path)],
            capture_output=True, text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("--texture-size", result.stderr)

    def test_rejects_unsupported_dimensions_without_writing(self):
        output = Path(self.temp.name) / "mesh.bin"
        for width, height in ((0, 512), (512, 2049)):
            with self.subTest(width=width, height=height):
                result = subprocess.run(
                    [sys.executable, str(Path(export_model.__file__)), str(self.path),
                     "-o", str(output), "--texture-size", str(width), str(height)],
                    capture_output=True, text=True,
                )
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("texture dimensions", result.stderr)
                self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()
