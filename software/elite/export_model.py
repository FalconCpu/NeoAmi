"""Convert a triangle-only Oolite DAT model to an FPGA mesh blob.

See model_format.md for the binary layout and Object3D loading instructions.
"""

import argparse
import math
from pathlib import Path
import re
import struct
import sys


def unit(vector, description):
    length = math.hypot(*vector)
    if not math.isfinite(length) or length == 0:
        raise ValueError(f"{description} has a zero or non-finite length")
    return tuple(value / length for value in vector)


def parse_dat(path):
    lines = []
    for number, line in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
        line = line.split("//", 1)[0].strip()
        if line:
            lines.append((number, line))

    cursor = 0

    def take():
        nonlocal cursor
        if cursor == len(lines):
            raise ValueError("unexpected end of file")
        result = lines[cursor]
        cursor += 1
        return result

    def count(name):
        number, line = take()
        parts = line.split()
        if len(parts) != 2 or parts[0] != name:
            raise ValueError(f"line {number}: expected {name} <count>")
        try:
            value = int(parts[1])
        except ValueError:
            raise ValueError(f"line {number}: invalid {name} count") from None
        if value <= 0 or value > 0xFFFFFFFF:
            raise ValueError(f"line {number}: {name} count must be a positive U32")
        return value

    def section(name):
        number, line = take()
        if line != name:
            raise ValueError(f"line {number}: expected {name}")

    def fields(line):
        return re.split(r"[\s,]+", line.strip())

    vertex_count = count("NVERTS")
    face_count = count("NFACES")
    section("VERTEX")
    vertices = []
    for _ in range(vertex_count):
        number, line = take()
        parts = fields(line)
        try:
            if len(parts) != 3:
                raise ValueError
            vertex = tuple(float(part) for part in parts)
        except ValueError:
            raise ValueError(f"line {number}: expected three vertex coordinates") from None
        if not all(math.isfinite(value) for value in vertex):
            raise ValueError(f"line {number}: non-finite vertex coordinate")
        vertices.append(vertex)

    section("FACES")
    faces = []
    winding_reversed = []
    for _ in range(face_count):
        number, line = take()
        parts = fields(line)
        try:
            if len(parts) != 10 or int(parts[6]) != 3:
                raise ValueError
            group, _, _ = (int(value) for value in parts[:3])
            normal = unit(tuple(float(value) for value in parts[3:6]), f"line {number}: face normal")
            indices = tuple(int(value) for value in parts[7:10])
        except ValueError as exc:
            if "face normal" in str(exc):
                raise
            raise ValueError(f"line {number}: expected a triangular DAT face") from None
        if any(index < 0 or index >= vertex_count for index in indices):
            raise ValueError(f"line {number}: vertex index out of range")
        a, b, c = (vertices[index] for index in indices)
        ab = tuple(y - x for x, y in zip(a, b))
        ac = tuple(y - x for x, y in zip(a, c))
        cross = (ab[1] * ac[2] - ab[2] * ac[1],
                 ab[2] * ac[0] - ab[0] * ac[2],
                 ab[0] * ac[1] - ab[1] * ac[0])
        area = math.hypot(*cross)
        if not math.isfinite(area) or area == 0:
            raise ValueError(f"line {number}: degenerate or non-finite triangle")
        dot = sum(x * y for x, y in zip(cross, normal))
        if not math.isfinite(dot) or abs(dot) <= area * 1e-8:
            raise ValueError(f"line {number}: face normal is perpendicular to triangle")
        reversed_winding = dot < 0
        if reversed_winding:
            indices = (indices[0], indices[2], indices[1])
        faces.append((group, normal, indices, area))
        winding_reversed.append(reversed_winding)

    number, line = take()
    if line != "TEXTURES":
        raise ValueError(f"line {number}: expected TEXTURES")
    textures = []
    texture_name = None
    for reversed_winding in winding_reversed:
        number, line = take()
        parts = fields(line)
        try:
            if len(parts) != 9:
                raise ValueError
            name = parts[0]
            sx, sy = float(parts[1]), float(parts[2])
            coordinates = tuple(float(part) for part in parts[3:])
        except ValueError:
            raise ValueError(f"line {number}: expected a texture name, two divisors and three UV pairs") from None
        if not math.isfinite(sx) or not math.isfinite(sy) or sx <= 0 or sy <= 0:
            raise ValueError(f"line {number}: texture divisors must be finite and positive")
        if texture_name is not None and name != texture_name:
            raise ValueError(f"line {number}: multiple textures are not supported")
        texture_name = name
        uv = [(coordinates[i] / sx, coordinates[i + 1] / sy) for i in (0, 2, 4)]
        if any(not math.isfinite(value) or value < 0 or value > 1 for pair in uv for value in pair):
            raise ValueError(f"line {number}: normalized texture coordinates must be finite and in 0..1")
        if reversed_winding:
            uv[1], uv[2] = uv[2], uv[1]
        textures.append(uv)
    number, line = take()
    if line != "END":
        raise ValueError(f"line {number}: expected TEXTURES or END (other DAT sections are unsupported)")
    if cursor != len(lines):
        raise ValueError(f"line {lines[cursor][0]}: unexpected data after END")
    return vertices, faces, textures


def build_mesh(vertices, faces, textures, width, height):
    # A vertex has one normal per smoothing group, so hard edges need copies.
    mapping = {}
    positions = []
    sums = []
    triangles = []
    for (group, normal, indices, area), uv in zip(faces, textures):
        triangle = []
        for original in indices:
            key = (original, group)
            if key not in mapping:
                mapping[key] = len(positions)
                positions.append(vertices[original])
                sums.append([0.0, 0.0, 0.0])
            index = mapping[key]
            for axis in range(3):
                sums[index][axis] += normal[axis] * area
            triangle.append(index)
        coordinates = tuple(value for u, v in uv
                            for value in (min(u * width, width - 1), min(v * height, height - 1)))
        triangles.append((*triangle, *coordinates))
    normals = [unit(vector, f"vertex {index} accumulated normal")
               for index, vector in enumerate(sums)]
    return positions, normals, triangles


def pack_mesh(positions, normals, triangles):
    data = bytearray()
    sections = []
    for name, fmt, records in (("vertices", "<3f", positions),
                               ("normals", "<3f", normals),
                               ("triangles", "<3I6f", triangles)):
        offset = len(data)
        data.extend(struct.pack("<I", len(records)))
        for record in records:
            data.extend(struct.pack(fmt, *record))
        sections.append((name, offset, len(records), len(data) - offset))
    return data, sections


def offset_report(sections, total):
    lines = [
        "All offsets are byte offsets from the start of the file.",
        "All values are little-endian. Each section starts with a U32 element count.",
        "",
    ]
    for name, offset, count, size in sections:
        if name == "triangles":
            fields = "U32 v1, v2, v3; float32 u1, v1tex, u2, v2tex, u3, v3tex"
            layout = "field offsets +0, +4, +8, +12, +16, +20, +24, +28, +32; stride 36"
        else:
            fields = "float32 x, y, z"
            layout = "field offsets +0, +4, +8; stride 12"
        lines.append(f"{name}: count at 0x{offset:04X} ({offset}), "
                     f"data at 0x{offset + 4:04X} ({offset + 4}), "
                     f"count {count}, section size {size} bytes")
        lines.append(f"  record: {fields}; {layout}")
    lines.extend(["", f"Total: {total} bytes (0x{total:X})", ""])
    return "\n".join(lines)


def export_texture(path, size=None):
    try:
        from PIL import Image
    except ImportError as exc:
        raise ValueError("texture export requires Pillow (install with: python -m pip install Pillow)") from exc
    with Image.open(path) as source:
        image = source.convert("RGB")
    if size is not None:
        image = image.resize(size, Image.Resampling.LANCZOS)
    width, height = image.size
    indexed = image.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    colors = indexed.getpalette()
    if colors is None:
        raise ValueError(f"{path}: quantized image has no palette")
    colors.extend([0] * (255 * 3 - len(colors)))
    palette = bytearray(struct.pack("<I", 0))
    for i in range(255):
        palette.extend(struct.pack("<I", (colors[3*i] << 16) | (colors[3*i+1] << 8) | colors[3*i+2]))
    pixels = bytes(value + 1 for value in indexed.tobytes())
    return width, height, pixels, palette


def tile_texture(pixels, width, height):
    if width <= 0 or height <= 0 or width % 4 or height % 4:
        raise ValueError("tiled texture width and height must be positive multiples of 4")
    if len(pixels) != width * height:
        raise ValueError("texture pixel count does not match its dimensions")
    return b"".join(
        pixels[(tile_y + row) * width + tile_x:(tile_y + row) * width + tile_x + 4]
        for tile_y in range(0, height, 4)
        for tile_x in range(0, width, 4)
        for row in range(4)
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path, help="triangle-only Oolite .dat model")
    parser.add_argument("-o", "--output", type=Path, help="binary output (default: model name .bin in current directory)")
    parser.add_argument("--offsets", type=Path, help="offset report (default: binary name .offsets.txt)")
    texture_args = parser.add_mutually_exclusive_group(required=True)
    texture_args.add_argument("--texture", type=Path, help="image to export as indexed pixels and palette (requires Pillow)")
    texture_args.add_argument("--texture-size", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"),
                              help="dimensions of an existing indexed texture; export mesh only")
    parser.add_argument("--resize", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"),
                        help="resize the image before export (requires --texture)")
    parser.add_argument("--tiled", action="store_true",
                        help="store the image as row-major 4x4 tiles (requires --texture)")
    args = parser.parse_args()
    if args.resize is not None and args.texture is None:
        parser.error("--resize requires --texture")
    if args.tiled and args.texture is None:
        parser.error("--tiled requires --texture")
    if args.resize is not None and not all(1 <= size <= 2048 for size in args.resize):
        parser.error("resize dimensions must be in 1..2048 for Iris texel coordinates")
    output = args.output or Path(args.model.stem + ".bin")
    offsets = args.offsets or output.with_suffix(".offsets.txt")
    texture_output = output.with_name(output.stem + ".texture.bin")
    palette_output = output.with_name(output.stem + ".palette.bin")
    try:
        paths = [args.model, output, offsets]
        if args.texture is not None:
            paths.extend([args.texture, texture_output, palette_output])
        if len({path.resolve() for path in paths}) != len(paths):
            parser.error("input and output paths must all be different")
        vertices, faces, textures = parse_dat(args.model)
        texture_result = None
        if args.texture is not None:
            texture_result = export_texture(args.texture, tuple(args.resize) if args.resize else None)
            width, height, _, _ = texture_result
            if args.tiled:
                width, height, pixels, palette = texture_result
                texture_result = (width, height, tile_texture(pixels, width, height), palette)
        else:
            width, height = args.texture_size
        if not (1 <= width <= 2048 and 1 <= height <= 2048):
            raise ValueError("texture dimensions must be in 1..2048 for Iris texel coordinates")
        data, sections = pack_mesh(*build_mesh(vertices, faces, textures, width, height))
        report = offset_report(sections, len(data))
        output.write_bytes(data)
        offsets.write_text(report, encoding="utf-8")
        if texture_result is not None:
            width, height, pixels, palette = texture_result
            texture_output.write_bytes(pixels)
            palette_output.write_bytes(palette)
    except (OSError, UnicodeError, ValueError, OverflowError, struct.error) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(f"Wrote {output} ({len(data)} bytes) and {offsets}")
    if texture_result is not None:
        width, height, pixels, palette = texture_result
        print(f"Wrote {texture_output} ({width}x{height}, {len(pixels)} bytes) and {palette_output} ({len(palette)} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
