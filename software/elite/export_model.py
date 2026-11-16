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


def parse_dat(path, clamp_uv=False):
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
    for _ in range(face_count):
        number, line = take()
        parts = fields(line)
        try:
            if len(parts) != 10 or int(parts[6]) != 3:
                raise ValueError
            group, _, _ = (int(value) for value in parts[:3])
            normal_values = tuple(float(value) for value in parts[3:6])
            if not all(math.isfinite(value) for value in normal_values):
                raise ValueError(f"line {number}: face normal has a non-finite length")
            normal = unit(normal_values, f"line {number}: face normal") if any(normal_values) else None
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
        faces.append((group, normal, indices, area, cross, number))

    number, line = take()
    if line != "TEXTURES":
        raise ValueError(f"line {number}: expected TEXTURES")
    textures = []
    texture_names = []
    clamped_coordinates = 0
    for _ in range(face_count):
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
        texture_names.append(name)
        uv = [(coordinates[i] / sx, coordinates[i + 1] / sy) for i in (0, 2, 4)]
        if any(not math.isfinite(value) for pair in uv for value in pair):
            raise ValueError(f"line {number}: normalized texture coordinates must be finite and in 0..1")
        if any(value < 0 or value > 1 for pair in uv for value in pair):
            if not clamp_uv:
                raise ValueError(f"line {number}: normalized texture coordinates must be finite and in 0..1")
            clamped_coordinates += sum(value < 0 or value > 1 for pair in uv for value in pair)
            uv = [(max(0.0, min(u, 1.0)), max(0.0, min(v, 1.0))) for u, v in uv]
        textures.append(uv)
    number, line = take()
    names = None
    if line.startswith("NAMES "):
        parts = line.split()
        try:
            if len(parts) != 2 or int(parts[1]) <= 0:
                raise ValueError
            name_count = int(parts[1])
        except ValueError:
            raise ValueError(f"line {number}: expected NAMES <count>") from None
        names = [take()[1] for _ in range(name_count)]
        if len(set(names)) != len(names):
            raise ValueError("duplicate material names")
        for i, name in enumerate(texture_names):
            if not re.fullmatch(r"[+-]?\d+", name):
                continue
            try:
                index = int(name)
                if index < 0 or index >= len(names):
                    raise ValueError
            except ValueError:
                raise ValueError(f"texture {i}: invalid material index {name}") from None
            texture_names[i] = names[index]
        number, line = take()
    elif len(set(texture_names)) != 1:
        raise ValueError("multiple textures require a NAMES section")

    vertex_normals = None
    if line == "NORMALS":
        vertex_normals = []
        for _ in range(vertex_count):
            normal_number, normal_line = take()
            parts = fields(normal_line)
            try:
                if len(parts) != 3:
                    raise ValueError
                normal = tuple(float(value) for value in parts)
            except ValueError:
                raise ValueError(f"line {normal_number}: expected three normal coordinates") from None
            vertex_normals.append(unit(normal, f"line {normal_number}: vertex normal"))
        number, line = take()
    if line != "END":
        raise ValueError(f"line {number}: expected TEXTURES or END (other DAT sections are unsupported)")
    if cursor != len(lines):
        raise ValueError(f"line {lines[cursor][0]}: unexpected data after END")

    oriented_faces = []
    for i, (group, normal, indices, area, cross, number) in enumerate(faces):
        if normal is None:
            if vertex_normals is None:
                raise ValueError(f"line {number}: face normal has a zero length and no vertex normals are supplied")
            normal = unit(tuple(sum(vertex_normals[index][axis] for index in indices)
                                for axis in range(3)), f"line {number}: averaged vertex normal")
        dot = sum(x * y for x, y in zip(cross, normal))
        if not math.isfinite(dot) or abs(dot) <= area * 1e-8:
            raise ValueError(f"line {number}: face normal is perpendicular to triangle")
        if dot < 0:
            indices = (indices[0], indices[2], indices[1])
            textures[i][1], textures[i][2] = textures[i][2], textures[i][1]
        oriented_faces.append((group, normal, indices, area))
    if clamped_coordinates:
        print(f"warning: clamped {clamped_coordinates} texture coordinates to 0..1 in {path}",
              file=sys.stderr)
    return vertices, oriented_faces, textures, texture_names, vertex_normals


def build_mesh(vertices, faces, textures, width, height, vertex_normals=None, regions=None, texture_names=None):
    position_indices = {}
    positions = []
    sums = {}
    triangles = []
    for (group, normal, indices, area), uv in zip(faces, textures):
        triangle = []
        for original in indices:
            if original not in position_indices:
                position_indices[original] = len(positions)
                positions.append(vertices[original])
            key = (original, group)
            if vertex_normals is None:
                total = sums.setdefault(key, [0.0, 0.0, 0.0])
                for axis in range(3):
                    total[axis] += normal[axis] * area
            else:
                sums[key] = vertex_normals[original]
            triangle.append((position_indices[original], key))
        if regions is None:
            x, y, region_width, region_height = 0, 0, width, height
        else:
            x, y, region_width, region_height = regions[texture_names[len(triangles)]]
        coordinates = [(x + min(u * region_width, region_width - 1),
                        y + min(v * region_height, region_height - 1)) for u, v in uv]
        triangles.append((triangle, coordinates))

    records = [(*position, 1) for position in positions]
    normal_indices = {}
    unique_normals = {}
    for key, vector in sums.items():
        normal = unit(vector, f"vertex {key[0]} accumulated normal")
        encoded = struct.pack("<3f", *normal)
        if encoded not in unique_normals:
            unique_normals[encoded] = len(records)
            records.append((*normal, 0))
        normal_indices[key] = unique_normals[encoded]

    packed_triangles = [
        tuple(value for (position, key), (u, v) in zip(triangle, coordinates)
              for value in (position, normal_indices[key], u, v))
        for triangle, coordinates in triangles
    ]
    return records, packed_triangles


def pack_mesh(vertices, triangles):
    # A 12-byte prefix places the first record on a 16-byte boundary when loaded aligned.
    data = bytearray(12)
    sections = []
    for name, fmt, records in (("vertices", "<3fI", vertices),
                               ("triangles", "<IIffIIffIIff", triangles)):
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
        "Bytes 0..11 are padding; vertex data is 16-byte aligned if the file base is aligned.",
        "",
    ]
    for name, offset, count, size in sections:
        if name == "triangles":
            fields = "three corners: U32 vertex, normal; float32 u, v"
            layout = "corner offsets +0, +16, +32; field offsets +0, +4, +8, +12; stride 48"
        else:
            fields = "float32 x, y, z; U32 kind (0=normal, 1=position)"
            layout = "field offsets +0, +4, +8, +12; stride 16"
        lines.append(f"{name}: count at 0x{offset:04X} ({offset}), "
                     f"data at 0x{offset + 4:04X} ({offset + 4}), "
                     f"count {count}, section size {size} bytes")
        lines.append(f"  record: {fields}; {layout}")
    lines.extend(["", f"Total: {total} bytes (0x{total:X})", ""])
    return "\n".join(lines)


def load_texture(path, size=None, specular=None):
    try:
        from PIL import Image, ImageChops
    except ImportError as exc:
        raise ValueError("texture export requires Pillow (install with: python -m pip install Pillow)") from exc
    with Image.open(path) as source:
        image = source.convert("RGB")
    if size is not None:
        image = image.resize(size, Image.Resampling.LANCZOS)
    if specular is not None:
        specular_path, strength = specular
        with Image.open(specular_path) as source:
            highlights = source.convert("RGB").resize(image.size, Image.Resampling.LANCZOS)
        highlights = highlights.point(lambda value: round(value * strength))
        image = ImageChops.add(image, highlights)
    return image


def export_texture(path, size=None, specular=None):
    image = load_texture(path, size, specular)
    return quantize_image(image)


def quantize_image(image):
    from PIL import Image

    width, height = image.size
    indexed = image.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    colors = indexed.getpalette()
    if colors is None:
        raise ValueError("quantized image has no palette")
    colors.extend([0] * (255 * 3 - len(colors)))
    palette = bytearray(struct.pack("<I", 0))
    for i in range(255):
        palette.extend(struct.pack("<I", (colors[3*i] << 16) | (colors[3*i+1] << 8) | colors[3*i+2]))
    pixels = bytes(value + 1 for value in indexed.tobytes())
    return width, height, pixels, palette


def export_material_atlas(materials, size, specular_maps=None):
    try:
        from PIL import Image
    except ImportError as exc:
        raise ValueError("texture export requires Pillow (install with: python -m pip install Pillow)") from exc
    width, height = size
    atlas = Image.new("RGB", size)
    regions = {}
    for name, path, x, y, region_width, region_height in materials:
        if name in regions:
            raise ValueError(f"duplicate material: {name}")
        if (x < 0 or y < 0 or region_width <= 0 or region_height <= 0 or
                x + region_width > width or y + region_height > height):
            raise ValueError(f"material {name}: region is outside the atlas")
        for other, (ox, oy, ow, oh) in regions.items():
            if x < ox + ow and ox < x + region_width and y < oy + oh and oy < y + region_height:
                raise ValueError(f"material {name}: region overlaps {other}")
        specular = specular_maps.get(name) if specular_maps is not None else None
        image = load_texture(path, (region_width, region_height), specular)
        atlas.paste(image, (x, y))
        regions[name] = (x, y, region_width, region_height)
    return (*quantize_image(atlas), regions)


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
    texture_args.add_argument("--material", nargs=6, action="append",
                              metavar=("NAME", "IMAGE", "X", "Y", "WIDTH", "HEIGHT"),
                              help="place a named material image in the texture atlas; repeat for each material")
    parser.add_argument("--atlas-size", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"),
                        help="dimensions of the material atlas (required with --material)")
    parser.add_argument("--specular", nargs=3, action="append", metavar=("NAME", "IMAGE", "STRENGTH"),
                        help="add a specular image to a material's diffuse image (strength 0..1); repeatable")
    parser.add_argument("--resize", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"),
                        help="resize the image before export (requires --texture)")
    parser.add_argument("--tiled", action="store_true",
                        help="store the image as row-major 4x4 tiles (requires --texture or --material)")
    parser.add_argument("--clamp-uv", action="store_true",
                        help="clamp out-of-range normalized texture coordinates to 0..1")
    args = parser.parse_args()
    if args.resize is not None and args.texture is None:
        parser.error("--resize requires --texture")
    if args.tiled and args.texture is None and args.material is None:
        parser.error("--tiled requires --texture or --material")
    if args.specular is not None and args.texture is None and args.material is None:
        parser.error("--specular requires --texture or --material")
    if (args.material is None) != (args.atlas_size is None):
        parser.error("--material and --atlas-size must be used together")
    if args.resize is not None and not all(1 <= size <= 2048 for size in args.resize):
        parser.error("resize dimensions must be in 1..2048 for Iris texel coordinates")
    output = args.output or Path(args.model.stem + ".bin")
    offsets = args.offsets or output.with_suffix(".offsets.txt")
    texture_output = output.with_name(output.stem + ".texture.bin")
    palette_output = output.with_name(output.stem + ".palette.bin")
    try:
        inputs = [args.model]
        outputs = [output, offsets]
        if args.texture is not None:
            inputs.append(args.texture)
        materials = []
        if args.material is not None:
            for name, path, x, y, width, height in args.material:
                materials.append((name, Path(path), int(x), int(y), int(width), int(height)))
                inputs.append(Path(path))
        specular_maps = {}
        for name, path, strength_text in args.specular or []:
            if name in specular_maps:
                raise ValueError(f"duplicate specular material: {name}")
            strength = float(strength_text)
            if not math.isfinite(strength) or not 0 <= strength <= 1:
                raise ValueError(f"material {name}: specular strength must be in 0..1")
            specular_maps[name] = (Path(path), strength)
            inputs.append(Path(path))
        if args.texture is not None or materials:
            outputs.extend([texture_output, palette_output])
        output_paths = [path.resolve() for path in outputs]
        if len(set(output_paths)) != len(output_paths) or set(output_paths) & {path.resolve() for path in inputs}:
            parser.error("input and output paths must all be different")
        vertices, faces, textures, texture_names, vertex_normals = parse_dat(args.model, args.clamp_uv)
        unknown_specular = set(specular_maps) - set(texture_names)
        if unknown_specular:
            raise ValueError(f"specular materials not used by the model: {sorted(unknown_specular)}")
        texture_result = None
        regions = None
        if args.texture is not None:
            if len(set(texture_names)) != 1:
                raise ValueError("multiple materials require --material and --atlas-size")
            texture_result = export_texture(args.texture, tuple(args.resize) if args.resize else None,
                                            specular_maps.get(texture_names[0]))
            width, height, _, _ = texture_result
        elif materials:
            if not all(1 <= size <= 2048 for size in args.atlas_size):
                raise ValueError("atlas dimensions must be in 1..2048 for Iris texel coordinates")
            specified = {material[0] for material in materials}
            used = set(texture_names)
            if specified != used:
                raise ValueError(f"material names must match the model; missing {sorted(used - specified)}, "
                                 f"unused {sorted(specified - used)}")
            width, height, pixels, palette, regions = export_material_atlas(
                materials, tuple(args.atlas_size), specular_maps)
            texture_result = (width, height, pixels, palette)
        else:
            if len(set(texture_names)) != 1:
                raise ValueError("multiple materials require --material and --atlas-size")
            width, height = args.texture_size
        if not (1 <= width <= 2048 and 1 <= height <= 2048):
            raise ValueError("texture dimensions must be in 1..2048 for Iris texel coordinates")
        if args.tiled:
            width, height, pixels, palette = texture_result
            texture_result = (width, height, tile_texture(pixels, width, height), palette)
        data, sections = pack_mesh(*build_mesh(vertices, faces, textures, width, height,
                                               vertex_normals, regions, texture_names))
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
