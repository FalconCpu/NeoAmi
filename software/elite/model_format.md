# FPGA mesh export

Run from this directory (Python standard library only):

```powershell
python .\export_model.py C:\Oolite\oolite.app\Resources\Models\cobra3_redux.dat
```

This writes `cobra3_redux.bin` and `cobra3_redux.offsets.txt` in the current
directory. Use `-o path.bin` and optionally `--offsets path.txt` to choose output
paths. The repository ignores `*.bin`; force-add the binary if it needs to be
committed. The converter supports Oolite DAT files with triangular faces,
optional `TEXTURES`, and no other sections. It ignores textures and face RGB:
the first face colour component is Oolite's smoothing-group ID. Non-triangular
faces and unsupported sections are rejected rather than silently discarded.

## Binary layout

Three consecutive arrays, each starting with a little-endian U32 element count:

| Array | Record (12 bytes, little-endian) |
|---|---|
| vertices | three IEEE-754 float32 values: x, y, z |
| normals | three IEEE-754 float32 values: x, y, z |
| triangles | three U32 vertex indices: v1, v2, v3 |

No pointers, padding, colours, texture data or extra file header are stored.
The offset report gives the precise count and data offsets for each export.
Array lengths count records, not bytes; vertices and normals have the same
length. The triangle indices address both arrays. All offsets are relative to
the beginning of the file.

Positions retain the DAT model's coordinates and scale. The converter normalizes
the supplied face normals, averages them weighted by triangle area within each
smoothing group, and duplicates vertices where groups meet. It reverses a face
whose winding disagrees with its supplied normal, so its geometric normal points
outwards. Normals are unit vectors suitable for the existing lighting code.

## Loading into Object3D

Read the file into suitably aligned memory and locate the arrays using their
counts: normals start at `vertices + 4 + vertexCount * 12`, triangles at
`normals + 4 + vertexCount * 12` (these names represent byte addresses). Create
`Object3D(vertexCount, triangleCount)`, then use `addVertex` with the matching
position and normal for each vertex. For each triangle use `addFace(new
Face(false, v1, v2, v3, color, color, color))`. For example, a neutral
`FaceColor(160.0, 160.0, 160.0)` supplies a base colour for Gouraud lighting.
Construct a separate `Face` for every triangle, as `Object3D.cleanup()` frees
each face. The blob is not itself an `Object3D` or an array of `Face` pointers.
The existing renderer then applies its per-vertex lighting and interpolation.
