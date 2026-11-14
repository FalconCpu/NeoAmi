# FPGA mesh export

Run from this directory (Python standard library only):

```powershell
python .\export_model.py C:\Oolite\oolite.app\Resources\Models\cobra3_redux.dat --texture-size 512 512
```

This writes `cobra3_redux.bin` and `cobra3_redux.offsets.txt` in the current
directory. Use `-o path.bin` and optionally `--offsets path.txt` to choose output
paths. `--texture-size` supplies the width and height in texels of an existing
texture. Alternatively, `--texture` obtains the dimensions from an image and
exports it as described below. The repository ignores `*.bin`; force-add the
binary if it needs to be committed. The converter supports Oolite DAT files
with triangular faces and one texture shared by all faces. It ignores face RGB:
the first face colour component is Oolite's smoothing-group ID. Non-triangular
faces, missing or invalid texture data, multiple textures and unsupported
sections are rejected rather than silently discarded.

## Export an image and palette

Install Pillow (`python -m pip install Pillow`) for image export, then run:

```powershell
python .\export_model.py C:\Oolite\oolite.app\Resources\Models\cobra3_redux.dat --texture C:\Oolite\oolite.app\Resources\Textures\cobra3_redux.png
```

In addition to the mesh and offset report, this writes:

- `cobra3_redux.texture.bin`: 512×512 raw 8-bit palette indices, 262,144
  bytes, no header or padding. Pixels are in row-major order, left to right,
  top to bottom; stride is 512 bytes.
- `cobra3_redux.palette.bin`: 256 little-endian U32 entries, 1,024 bytes.
  Each entry is `0x00RRGGBB`. Index 0 is reserved, and all image pixels use
  indices 1–255 because Iris currently treats index 0 as transparent.

The image is quantized to 255 colours without dithering. Alpha is ignored.
Load the raw image into memory, load the palette into the selected
`VGA_PALETTE` bank, and keep the image buffer alive while Iris displays it.
These image files are separate from the mesh. Both `.bin` files are ignored
by Git.

For a 128×128 texture and matching UVs, keeping the 512×512 files intact:

```powershell
python .\export_model.py C:\Oolite\oolite.app\Resources\Models\cobra3_redux.dat --texture C:\Oolite\oolite.app\Resources\Textures\cobra3_redux.png --resize 128 128 -o cobra3_redux_128.bin
```

The image is resized with Lanczos filtering before quantization. The resulting
mesh, `cobra3_redux_128.texture.bin` (16,384 bytes) and
`cobra3_redux_128.palette.bin` must be used together. Set the texture stride to
128 bytes; mesh array offsets remain unchanged for this model.

### Optional 4×4 tiled texture

Pass `--tiled` with `--texture` to rearrange the exported indices into 4×4
tiles. For example:

```powershell
python .\export_model.py C:\Oolite\oolite.app\Resources\Models\cobra3_redux.dat --texture C:\Oolite\oolite.app\Resources\Textures\cobra3_redux.png --resize 128 128 --tiled -o cobra3_redux_128_tiled.bin
```

Width and height must both be multiples of four; no padding or header is added.
Tiles are ordered left to right, then top to bottom. Within each 16-byte tile,
pixels are ordered left to right, then top to bottom. For integer texel
coordinates `(u, v)` and image width `W`, the byte offset is:

```text
((v / 4) * (W / 4) + (u / 4)) * 16 + (v % 4) * 4 + (u % 4)
```

The divisions above are integer divisions. The texture base address should be
16-byte aligned to align each tile with an Iris cache line. For an address
generator using the existing stride field as the logical image width in bytes,
use `W` (128 for this example); one full row of tiles occupies `4 * W` bytes.
UVs, mesh and palette are identical to the linear export at the same size.
The FPGA must select its tiled addressing mode for these pixel data; existing
linear bitmap rendering cannot interpret them. Linear export remains the default.

## Binary layout

Three consecutive arrays, each starting with a little-endian U32 element count:

| Array | Record (little-endian) |
|---|---|
| vertices | 12 bytes: three IEEE-754 float32 values, x, y, z |
| normals | 12 bytes: three IEEE-754 float32 values, x, y, z |
| triangles | 36 bytes: three U32 vertex indices v1, v2, v3, then six float32 values u1, v1tex, u2, v2tex, u3, v3tex |

Each UV pair belongs to the corresponding triangle corner. The exporter
divides DAT coordinates by their per-face divisors, multiplies by image width
or height, and clamps to the last texel (width − 1 or height − 1). Coordinates
are fractional texels, not normalized values; U increases left to right and V
follows the image's top-to-bottom row order. The selected dimensions must be
1–2048 for Iris's signed 12-bit texel coordinates. Image boundaries are not
enforced by Iris during interpolation.

The face format is **incompatible with the old 12-byte face records**; update
the FPL `Face` struct and regenerate the blob together. The count and start
offset of the faces array are unchanged if the geometry is unchanged.
No pointers, padding, colours, texture pixels or extra file header are stored.
The offset report gives the precise count and data offsets for each export.
Array lengths count records, not bytes; vertices and normals have the same
length. The triangle indices address both arrays. All offsets are relative to
the beginning of the file.

Positions retain the DAT model's coordinates and scale. The converter normalizes
the supplied face normals, averages them weighted by triangle area within each
smoothing group, and duplicates vertices where groups meet. It reverses a face
whose winding disagrees with its supplied normal, so its geometric normal points
outwards; the corresponding UV pairs follow their vertices when reversed.
Normals are unit vectors suitable for the existing lighting code.

## Loading into Object3D

The offset report gives the count and data offsets for the array views used by
the current loader. For this Cobra, the face count is at byte 1016 and face
data starts at byte 1020. Each `Array<Face>` element must use the 36-byte field
order above; keep the loaded buffer alive while its array views are in use.
