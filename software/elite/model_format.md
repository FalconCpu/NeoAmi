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
with triangular faces, including named materials and per-vertex normals. It
ignores face RGB: the first face colour component is Oolite's smoothing-group
ID. Non-triangular faces, missing or invalid texture data and unsupported
sections are rejected rather than silently discarded.

### Batch export the installed Oolite models

Run `.\gen_exports.ps1` to export the `oolite_` models listed in the script
to `.\export`, using 512×512 tiled atlases and 25% specular where a specular
map is configured. Existing output files with the same names are overwritten.
Use `-OoliteResources` or `-OutputDirectory` to choose different paths.
Each model receives its own palette; displaying several models simultaneously
requires suitable palette-bank management or a shared palette.

The list includes station and other subentity meshes as separate exports; it
does not assemble them into their parent models. Three models in the supplied
Oolite installation contain UV coordinates slightly outside 0..1. Their
entries use `--clamp-uv`, which clips those coordinates and reports how many
were clamped. Without this option, out-of-range coordinates remain an error.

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

### Named material atlas

For the larger `oolite_cobra3.dat`, combine the two diffuse materials into a
single 512×512 tiled atlas:

```powershell
python .\export_model.py C:\Oolite\oolite.app\Resources\Models\oolite_cobra3.dat --atlas-size 512 512 --material Gun C:\Oolite\oolite.app\Resources\Textures\oolite_cobra3_subents.png 384 0 128 128 --material Hull C:\Oolite\oolite.app\Resources\Textures\oolite_cobra3_diffuse.png 0 0 384 384 --tiled -o oolite_cobra3.bin
```

Each `--material` specifies the DAT material name, image, and its atlas
rectangle as `X Y WIDTH HEIGHT`. Every named material must be supplied once;
rectangles must fit without overlapping. Images are resized to their rectangles
before the atlas is quantized to one palette, and face UVs are remapped to
their material's rectangle. The atlas ignores alpha, normal and emission maps.

To bake in some of the hull's specular image, add:

```powershell
--specular Hull C:\Oolite\oolite.app\Resources\Textures\oolite_cobra3_specular.png 0.25
```

`--specular NAME IMAGE STRENGTH` may be repeated for different materials and
also works with `--texture` for a single-material model. Strength is between
0 and 1; each output RGB channel is `min(255, diffuse + strength * specular)`
after resizing. Without this option, diffuse images are unchanged. This is a
static approximation, not view-dependent specular lighting; image alpha is
ignored.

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

The file begins with 12 zero padding bytes, followed by two arrays, each
starting with a little-endian U32 element count:

| Array | Record (little-endian) |
|---|---|
| vertices | 16 bytes: float32 x, y, z, then U32 kind (0 = normal, 1 = position) |
| triangles | 48 bytes: three corners, each consisting of U32 position index, U32 normal index, float32 u, float32 v |

Both indices refer to the combined vertices array. Positions come first, followed
by normals; the `kind` field distinguishes them. Only referenced positions are
exported. Equal normals are deduplicated by their exact float32 encoding, with
no approximate merging. A position may have different normal indices in
different faces, including at a smoothing-group boundary.

The vertex count is at byte 12 and vertex data starts at byte 16. Thus each
16-byte vertex fits in one cache line **if the file is loaded at a 16-byte
aligned address**. The face count is at `16 + 16 * vertex_count`, immediately
followed by face records. The leading padding is part of the file, not part of
either array.

Each UV pair belongs to the corresponding triangle corner. The exporter
divides DAT coordinates by their per-face divisors, multiplies by image width
or height, and clamps to the last texel (width − 1 or height − 1). Coordinates
are fractional texels, not normalized values; U increases left to right and V
follows the image's top-to-bottom row order. The selected dimensions must be
1–2048 for Iris's signed 12-bit texel coordinates. Image boundaries are not
enforced by Iris during interpolation.

This format is **incompatible with previous exports**: update the FPL `Vertex`
and `Face` structs and loader and regenerate the blob together. Other than the
12-byte leading padding, no pointers, padding, colours, texture pixels or
extra file header are stored. The offset report gives the precise count and
data offsets for each export. Array lengths count records, not bytes. All
offsets are relative to the beginning of the file.

Positions retain the DAT model's coordinates and scale. When vertex normals are
present, the converter normalizes and uses them. Otherwise it normalizes face
normals and averages them weighted by triangle area within each smoothing group.
A face is reversed if its winding
disagrees with its face normal, or with the average vertex normal when no face
normal is supplied; the UV pairs follow their vertices. Normals are unit vectors
suitable for the existing lighting code.

## Loading into Object3D

With a 16-byte-aligned `data` pointer from `loadFile`, the array views are:

```fpl
val vertices = unsafe((data + 16) as Array<Vertex>)
val faces = unsafe((data + 20 + vertices.length * 16) as Array<Face>)
```

Each array pointer addresses the first record; its U32 count is immediately
before it. `Array<Face>` must use the 48-byte field order above. Keep the loaded
buffer alive while its array views are in use.
