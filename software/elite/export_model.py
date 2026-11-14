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
        if dot < 0:
            indices = (indices[0], indices[2], indices[1])
        faces.append((group, normal, indices, area))

    number, line = take()
    if line == "TEXTURES":
        for _ in range(face_count):
            take()
        number, line = take()
    if line != "END":
        raise ValueError(f"line {number}: expected TEXTURES or END (other DAT sections are unsupported)")
    if cursor != len(lines):
        raise ValueError(f"line {lines[cursor][0]}: unexpected data after END")
    return vertices, faces


def build_mesh(vertices, faces):
    # A vertex has one normal per smoothing group, so hard edges need copies.
    mapping = {}
    positions = []
    sums = []
    triangles = []
    for group, normal, indices, area in faces:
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
        triangles.append(tuple(triangle))
    normals = [unit(vector, f"vertex {index} accumulated normal")
               for index, vector in enumerate(sums)]
    return positions, normals, triangles


def pack_mesh(positions, normals, triangles):
    data = bytearray()
    sections = []
    for name, fmt, records in (("vertices", "<3f", positions),
                               ("normals", "<3f", normals),
                               ("triangles", "<3I", triangles)):
        offset = len(data)
        data.extend(struct.pack("<I", len(records)))
        for record in records:
            data.extend(struct.pack(fmt, *record))
        sections.append((name, offset, len(records), len(data) - offset))
    return data, sections


def offset_report(sections, total):
    lines = [
        "All offsets are byte offsets from the start of the file.",
        "All values are little-endian. Each section is U32 count + count x 12-byte records.",
        "",
    ]
    for name, offset, count, size in sections:
        fields = "U32 v1, v2, v3" if name == "triangles" else "float32 x, y, z"
        lines.append(f"{name}: count at 0x{offset:04X} ({offset}), "
                     f"data at 0x{offset + 4:04X} ({offset + 4}), "
                     f"count {count}, section size {size} bytes")
        lines.append(f"  record: {fields}; field offsets +0, +4, +8; stride 12")
    lines.extend(["", f"Total: {total} bytes (0x{total:X})", ""])
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path, help="triangle-only Oolite .dat model")
    parser.add_argument("-o", "--output", type=Path, help="binary output (default: model name .bin in current directory)")
    parser.add_argument("--offsets", type=Path, help="offset report (default: binary name .offsets.txt)")
    args = parser.parse_args()
    output = args.output or Path(args.model.stem + ".bin")
    offsets = args.offsets or output.with_suffix(".offsets.txt")
    if len({args.model.resolve(), output.resolve(), offsets.resolve()}) != 3:
        parser.error("input, binary output and offset report must be different files")
    try:
        vertices, faces = parse_dat(args.model)
        data, sections = pack_mesh(*build_mesh(vertices, faces))
        report = offset_report(sections, len(data))
        output.write_bytes(data)
        offsets.write_text(report, encoding="utf-8")
    except (OSError, UnicodeError, ValueError, OverflowError, struct.error) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(f"Wrote {output} ({len(data)} bytes) and {offsets}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
