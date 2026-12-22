#!/usr/bin/env python3

import argparse
from pathlib import Path


SOURCE_WIDTH = 512
HEIGHT = 256
PADDING = 256


def pad_image(source: Path, destination: Path) -> None:
    source_data = source.read_bytes()
    expected_size = SOURCE_WIDTH * HEIGHT
    if len(source_data) != expected_size:
        raise ValueError(
            f"{source} is {len(source_data)} bytes; expected "
            f"{expected_size} bytes for a {SOURCE_WIDTH}x{HEIGHT} image"
        )
    if 255 in source_data:
        raise ValueError("source contains color index 255, which cannot be bumped")

    padded_row_width = SOURCE_WIDTH + 2 * PADDING
    padded_data = bytearray([1]) * (padded_row_width * HEIGHT)
    shifted_data = bytes(color + 1 for color in source_data)

    for row in range(HEIGHT):
        source_offset = row * SOURCE_WIDTH
        padded_offset = row * padded_row_width + PADDING
        padded_data[padded_offset:padded_offset + SOURCE_WIDTH] = (
            shifted_data[source_offset:source_offset + SOURCE_WIDTH]
        )

    destination.write_bytes(padded_data)


def main() -> None:
    script_dir = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(
        description="Bump road colors by one and add 256 color-1 pixels per side."
    )
    parser.add_argument(
        "source",
        nargs="?",
        type=Path,
        default=script_dir / "road1.bin",
        help="512x256 input image (default: road1.bin)",
    )
    parser.add_argument(
        "destination",
        nargs="?",
        type=Path,
        default=script_dir / "road1_padded.bin",
        help="1024x256 output image (default: road1_padded.bin)",
    )
    args = parser.parse_args()

    pad_image(args.source, args.destination)


if __name__ == "__main__":
    main()
