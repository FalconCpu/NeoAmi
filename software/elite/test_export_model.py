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
        vertices, faces, textures, _, _ = export_model.parse_dat(self.path)
        records, triangles = export_model.build_mesh(vertices, faces, textures, 8, 16)
        self.assertEqual(len(records), 7)
        self.assertEqual([tuple(face[i] for i in (0, 4, 8)) for face in triangles],
                         [(0, 1, 2), (0, 3, 1), (0, 1, 2)])
        self.assertEqual([triangles[0][i:i+4] for i in (0, 4, 8)],
                         [(0, 4, 0, 0), (1, 4, 4, 0), (2, 5, 0, 15)])
        self.assertEqual([triangles[2][i:i+4] for i in (0, 4, 8)],
                         [(0, 5, 2, 8), (1, 5, 6, 15), (2, 5, 4, 12)])
        self.assertEqual([records[triangles[2][i]][:3] for i in (0, 4, 8)],
                         [vertices[0], vertices[1], vertices[2]])
        for actual, expected in zip(records[4][:3], (0, 2 / math.sqrt(5), 1 / math.sqrt(5))):
            self.assertAlmostEqual(actual, expected)
        self.assertEqual(records[5], (0, 0, 1, 0))
        self.assertNotEqual(triangles[0][1], triangles[2][1])

    def test_normal_deduplication_uses_exported_float32_values(self):
        vertices = [(0, 0, 0), (1, 0, 0), (0, 1, 0), (1, 1, 0)]
        faces = [(0, (0, 0, 1), (0, 1, 2), 1),
                 (0, (0, 0, 1), (1, 3, 2), 1)]
        uv = [[(0, 0)] * 3] * 2
        normals = [(0.6, 0.8, 0), (0.600000001, 0.8, 0),
                   (0.6001, 0.8, 0), (0.6, 0.8, 0)]
        records, triangles = export_model.build_mesh(vertices, faces, uv, 1, 1, normals)
        self.assertEqual(len(records), 6)
        self.assertEqual(triangles[0][1], triangles[0][5])
        self.assertEqual(triangles[0][1], triangles[1][5])
        self.assertNotEqual(triangles[0][1], triangles[0][9])
        self.assertEqual(triangles[0][9], triangles[1][9])

    def test_binary_and_offset_report(self):
        output = Path(self.temp.name) / "mesh.bin"
        result = subprocess.run(
            [sys.executable, str(Path(export_model.__file__)), str(self.path),
             "-o", str(output), "--texture-size", "8", "16"],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        data = output.read_bytes()
        self.assertEqual(len(data), 276)
        self.assertEqual(data[:12], bytes(12))
        self.assertEqual(struct.unpack_from("<I", data, 12), (7,))
        self.assertEqual(struct.unpack_from("<3fI", data, 16), (0, 0, 0, 1))
        self.assertAlmostEqual(struct.unpack_from("<3fI", data, 80)[1], 2 / math.sqrt(5))
        self.assertEqual(struct.unpack_from("<3fI", data, 96), (0, 0, 1, 0))
        self.assertEqual(struct.unpack_from("<I", data, 128), (3,))
        self.assertEqual(struct.unpack_from("<IIffIIffIIff", data, 228),
                         (0, 5, 2, 8, 1, 5, 6, 15, 2, 5, 4, 12))
        report = output.with_suffix(".offsets.txt").read_text(encoding="utf-8")
        self.assertIn("vertices: count at 0x000C (12), data at 0x0010 (16)", report)
        self.assertIn("triangles: count at 0x0080 (128), data at 0x0084 (132)", report)
        self.assertIn("stride 48", report)
        self.assertIn("Total: 276 bytes", report)

    def test_named_materials_vertex_normals_and_tiled_atlas(self):
        if Image is None:
            self.skipTest("Pillow is required for texture export")
        self.path.write_text("""\
NVERTS 4
NFACES 2
VERTEX
0 0 0
1 0 0
0 1 0
1 1 0
FACES
0 0 0 0 0 0 3 0 2 1
0 0 0 0 0 0 3 1 3 2
TEXTURES
0 1 1 0 0 0 1 1 0
1 1 1 0 0 1 0 0 1
NAMES 2
Gun
Hull
NORMALS
0 0 1
0 0 1
0 0 1
0 0 1
END
""", encoding="utf-8")
        gun = Path(self.temp.name) / "gun.png"
        hull = Path(self.temp.name) / "hull.png"
        Image.new("RGB", (4, 4), (255, 0, 0)).save(gun)
        Image.new("RGB", (4, 4), (0, 255, 0)).save(hull)
        output = Path(self.temp.name) / "mesh.bin"
        command = [sys.executable, str(Path(export_model.__file__)), str(self.path),
                   "-o", str(output), "--atlas-size", "8", "4", "--tiled",
                   "--material", "Gun", str(gun), "0", "0", "4", "4",
                   "--material", "Hull", str(hull), "4", "0", "4", "4"]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        data = output.read_bytes()
        self.assertEqual(struct.unpack_from("<I", data, 12), (5,))
        self.assertEqual(struct.unpack_from("<3fI", data, 80), (0, 0, 1, 0))
        self.assertEqual(struct.unpack_from("<IIffIIffIIff", data, 100),
                         (0, 4, 0, 0, 1, 4, 3, 0, 2, 4, 0, 3))
        self.assertEqual(struct.unpack_from("<IIffIIffIIff", data, 148),
                         (1, 4, 4, 0, 3, 4, 7, 0, 2, 4, 4, 3))
        pixels = output.with_name("mesh.texture.bin").read_bytes()
        palette = output.with_name("mesh.palette.bin").read_bytes()
        self.assertEqual(len(pixels), 32)
        self.assertEqual(struct.unpack_from("<I", palette, pixels[0] * 4)[0], 0xff0000)
        self.assertEqual(struct.unpack_from("<I", palette, pixels[16] * 4)[0], 0x00ff00)

        specular = Path(self.temp.name) / "specular.png"
        Image.new("RGB", (2, 2), (64, 64, 64)).save(specular)
        result = subprocess.run(command + ["--specular", "Hull", str(specular), "0.5"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(output.read_bytes(), data)
        pixels = output.with_name("mesh.texture.bin").read_bytes()
        palette = output.with_name("mesh.palette.bin").read_bytes()
        self.assertEqual(struct.unpack_from("<I", palette, pixels[0] * 4)[0], 0xff0000)
        self.assertEqual(struct.unpack_from("<I", palette, pixels[16] * 4)[0], 0x20ff20)

        missing = subprocess.run(command[:-7], capture_output=True, text=True)
        self.assertNotEqual(missing.returncode, 0)
        self.assertIn("missing", missing.stderr)
        overlap = command.copy()
        overlap[-4] = "2"
        result = subprocess.run(overlap, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("overlaps", result.stderr)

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

    def test_specular_blending_and_validation(self):
        if Image is None:
            self.skipTest("Pillow is required for texture export")
        diffuse = Path(self.temp.name) / "diffuse.png"
        specular = Path(self.temp.name) / "specular.png"
        image = Image.new("RGB", (2, 2))
        image.putdata([(100, 10, 250), (0, 0, 0), (10, 20, 30), (200, 150, 100)])
        image.save(diffuse)
        Image.new("RGB", (1, 1), (100, 20, 20)).save(specular)
        output = Path(self.temp.name) / "mesh.bin"
        command = [sys.executable, str(Path(export_model.__file__)), str(self.path),
                   "-o", str(output), "--texture", str(diffuse)]

        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        mesh = output.read_bytes()
        texture_path = output.with_name("mesh.texture.bin")
        palette_path = output.with_name("mesh.palette.bin")
        original = (texture_path.read_bytes(), palette_path.read_bytes())

        result = subprocess.run(command + ["--specular", "image.png", str(specular), "0"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((texture_path.read_bytes(), palette_path.read_bytes()), original)

        result = subprocess.run(command + ["--specular", "image.png", str(specular), "0.5"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(output.read_bytes(), mesh)
        pixels = texture_path.read_bytes()
        palette = palette_path.read_bytes()
        colors = [struct.unpack_from("<I", palette, index * 4)[0] for index in pixels]
        self.assertEqual(colors, [0x9614ff, 0x320a0a, 0x3c1e28, 0xfaa06e])

        for options in (["--specular", "image.png", str(specular), "nan"],
                        ["--specular", "image.png", str(specular), "-0.1"],
                        ["--specular", "image.png", str(specular), "1.1"],
                        ["--specular", "unknown", str(specular), "0.5"],
                        ["--specular", "image.png", str(specular), "0.5",
                         "--specular", "image.png", str(specular), "0.5"]):
            with self.subTest(options=options):
                result = subprocess.run(command + options, capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(texture_path.read_bytes(), pixels)
                self.assertEqual(palette_path.read_bytes(), palette)

        specular_data = specular.read_bytes()
        result = subprocess.run(command + ["-o", str(specular), "--specular", "image.png", str(specular), "0.5"],
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(specular.read_bytes(), specular_data)
        result = subprocess.run(
            [sys.executable, str(Path(export_model.__file__)), str(self.path),
             "--texture-size", "2", "2", "--specular", "image.png", str(specular), "0.5"],
            capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("--specular requires", result.stderr)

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

    def test_resize_exports_matching_image_and_mesh_uvs(self):
        if Image is None:
            self.skipTest("Pillow is required for texture export")
        image_path = Path(self.temp.name) / "image.png"
        image = Image.new("RGB", (4, 4))
        image.putdata([(x * 60, y * 60, 20) for y in range(4) for x in range(4)])
        image.save(image_path)
        output = Path(self.temp.name) / "small.bin"
        result = subprocess.run(
            [sys.executable, str(Path(export_model.__file__)), str(self.path),
             "-o", str(output), "--texture", str(image_path), "--resize", "2", "2"],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        pixels = (output.parent / "small.texture.bin").read_bytes()
        palette = (output.parent / "small.palette.bin").read_bytes()
        self.assertEqual(len(pixels), 4)
        self.assertNotIn(0, pixels)
        decoded = []
        for index in pixels:
            color = struct.unpack_from("<I", palette, index * 4)[0]
            decoded.append(((color >> 16) & 255, (color >> 8) & 255, color & 255))
        expected = image.resize((2, 2), Image.Resampling.LANCZOS)
        self.assertEqual(decoded, list(expected.getdata()))
        face = struct.unpack_from("<IIffIIffIIff", output.read_bytes(), 132)
        self.assertEqual(face, (0, 4, 0, 0, 1, 4, 1, 0, 2, 5, 0, 1))

    def test_resize_rejects_missing_image_or_invalid_dimensions(self):
        output = Path(self.temp.name) / "small.bin"
        command = [sys.executable, str(Path(export_model.__file__)), str(self.path), "-o", str(output)]
        for options in (["--texture-size", "2", "2", "--resize", "1", "1"],
                        ["--texture", "missing.png", "--resize", "0", "128"]):
            with self.subTest(options=options):
                result = subprocess.run(command + options, capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("--resize" if options[0] == "--texture-size" else "dimensions", result.stderr)
                self.assertFalse(output.exists())

    def test_tiled_layout_for_multiple_tile_rows_and_columns(self):
        linear = bytes(range(64))
        tiled = export_model.tile_texture(linear, 8, 8)
        self.assertEqual(tiled, bytes([
            0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
            4, 5, 6, 7, 12, 13, 14, 15, 20, 21, 22, 23, 28, 29, 30, 31,
            32, 33, 34, 35, 40, 41, 42, 43, 48, 49, 50, 51, 56, 57, 58, 59,
            36, 37, 38, 39, 44, 45, 46, 47, 52, 53, 54, 55, 60, 61, 62, 63,
        ]))
        with self.assertRaisesRegex(ValueError, "multiples of 4"):
            export_model.tile_texture(bytes(35), 7, 5)

    def test_tiled_export_retains_mesh_uvs_and_palette(self):
        if Image is None:
            self.skipTest("Pillow is required for texture export")
        image_path = Path(self.temp.name) / "image.png"
        image = Image.new("RGB", (8, 8))
        image.putdata([(x * 30, y * 30, (x + y) * 15) for y in range(8) for x in range(8)])
        image.save(image_path)
        output = Path(self.temp.name) / "mesh.bin"
        command = [sys.executable, str(Path(export_model.__file__)), str(self.path),
                   "-o", str(output), "--texture", str(image_path)]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        mesh = output.read_bytes()
        linear = (output.parent / "mesh.texture.bin").read_bytes()
        palette = (output.parent / "mesh.palette.bin").read_bytes()
        result = subprocess.run(command + ["--tiled"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(output.read_bytes(), mesh)
        self.assertEqual((output.parent / "mesh.palette.bin").read_bytes(), palette)
        tiled = (output.parent / "mesh.texture.bin").read_bytes()
        for v in range(8):
            for u in range(8):
                offset = ((v // 4) * 2 + u // 4) * 16 + (v % 4) * 4 + u % 4
                self.assertEqual(tiled[offset], linear[v * 8 + u])

    def test_tiled_export_rejects_missing_image_or_unaligned_size(self):
        if Image is None:
            self.skipTest("Pillow is required for texture export")
        image_path = Path(self.temp.name) / "image.png"
        Image.new("RGB", (8, 5)).save(image_path)
        output = Path(self.temp.name) / "mesh.bin"
        command = [sys.executable, str(Path(export_model.__file__)), str(self.path), "-o", str(output)]
        for options in (["--texture-size", "8", "8", "--tiled"],
                        ["--texture", str(image_path), "--tiled"]):
            with self.subTest(options=options):
                result = subprocess.run(command + options, capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("--tiled" if options[0] == "--texture-size" else "multiples of 4", result.stderr)
                self.assertFalse(output.exists())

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

    def test_literal_and_indexed_texture_names_with_names_section(self):
        model = MODEL.replace("image.png", "0", 1).replace("END\n", "NAMES 1\nimage.png\nEND\n")
        self.path.write_text(model, encoding="utf-8")
        self.assertEqual(export_model.parse_dat(self.path)[3], ["image.png"] * 3)
        self.path.write_text(model.replace("0 2 4  0 0", "1 2 4  0 0", 1), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "invalid material index"):
            export_model.parse_dat(self.path)

    def test_clamping_out_of_range_uv_is_opt_in_and_warns(self):
        self.path.write_text(MODEL.replace("image.png 2 4  0 0", "image.png 2 4  -0.01 4.01", 1),
                             encoding="utf-8")
        output = Path(self.temp.name) / "mesh.bin"
        command = [sys.executable, str(Path(export_model.__file__)), str(self.path),
                   "-o", str(output), "--texture-size", "8", "16"]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(output.exists())
        result = subprocess.run(command + ["--clamp-uv"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("clamped 2 texture coordinates", result.stderr)
        face = struct.unpack_from("<IIffIIffIIff", output.read_bytes(), 132)
        self.assertEqual(face[2:4], (0, 15))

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
