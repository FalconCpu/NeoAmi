#!/usr/bin/env python3
"""Plot VERTEXES and LINEDEFS dumped by main.fpl."""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path


VERTEX_RE = re.compile(
    r"^\s*Vertex\s+(\d+)\s*:\s*x\s*=\s*(-?\d+)\s+y\s*=\s*(-?\d+)\s*$",
    re.IGNORECASE,
)
LINEDEF_RE = re.compile(
    r"^\s*LineDef\s*:\s*"
    r"v1\s*=\s*(-?\d+)\s+"
    r"v2\s*=\s*(-?\d+)\s+"
    r"flags\s*=\s*(-?\d+)\s+"
    r"special\s*=\s*(-?\d+)\s+"
    r"tag\s*=\s*(-?\d+)\s+"
    r"sideFront\s*=\s*(-?\d+)\s+"
    r"sideBack\s*=\s*(-?\d+)\s*$",
    re.IGNORECASE,
)


def parse_dump(path: Path) -> tuple[dict[int, tuple[int, int]], list[tuple[int, ...]]]:
    vertices: dict[int, tuple[int, int]] = {}
    linedefs: list[tuple[int, ...]] = []

    with path.open(encoding="utf-8", errors="replace") as dump:
        for line_number, line in enumerate(dump, start=1):
            match = VERTEX_RE.match(line)
            if match:
                index, x, y = map(int, match.groups())
                if index in vertices:
                    raise ValueError(f"line {line_number}: duplicate vertex {index}")
                vertices[index] = (x, y)
                continue

            match = LINEDEF_RE.match(line)
            if match:
                linedefs.append(tuple(map(int, match.groups())))

    if not vertices:
        raise ValueError("no vertex records found")
    if not linedefs:
        raise ValueError("no linedef records found")

    invalid_references = sorted(
        {
            vertex
            for linedef in linedefs
            for vertex in linedef[:2]
            if vertex not in vertices
        }
    )
    if invalid_references:
        shown = ", ".join(map(str, invalid_references[:10]))
        suffix = "..." if len(invalid_references) > 10 else ""
        raise ValueError(f"linedefs reference missing vertices: {shown}{suffix}")

    return vertices, linedefs


def plot_map(
    vertices: dict[int, tuple[int, int]],
    linedefs: list[tuple[int, ...]],
    output: Path,
    title: str,
    show: bool,
) -> None:
    try:
        import matplotlib.pyplot as plt
        from matplotlib.collections import LineCollection
    except ImportError as error:
        raise RuntimeError(
            "matplotlib is required; install it with: python -m pip install matplotlib"
        ) from error

    categories = {
        "One-sided wall": ([], "#202020", 1.2),
        "Two-sided boundary": ([], "#2580b3", 0.9),
        "Action linedef": ([], "#e06c00", 1.5),
    }

    for v1, v2, _flags, special, _tag, _side_front, side_back in linedefs:
        segment = (vertices[v1], vertices[v2])
        if special:
            category = "Action linedef"
        elif side_back >= 0:
            category = "Two-sided boundary"
        else:
            category = "One-sided wall"
        categories[category][0].append(segment)

    figure, axes = plt.subplots(figsize=(10, 10))
    for label, (segments, color, width) in categories.items():
        if segments:
            axes.add_collection(
                LineCollection(
                    segments,
                    colors=color,
                    linewidths=width,
                    label=f"{label} ({len(segments)})",
                )
            )

    xs, ys = zip(*vertices.values())
    span_x = max(xs) - min(xs)
    span_y = max(ys) - min(ys)
    margin_x = max(span_x * 0.03, 1)
    margin_y = max(span_y * 0.03, 1)
    axes.set_xlim(min(xs) - margin_x, max(xs) + margin_x)
    axes.set_ylim(min(ys) - margin_y, max(ys) + margin_y)
    axes.set_aspect("equal", adjustable="box")
    axes.set_title(
        f"{title}\n{len(vertices)} vertices, {len(linedefs)} linedefs"
    )
    axes.set_xlabel("x")
    axes.set_ylabel("y")
    axes.legend(loc="best")
    axes.grid(True, alpha=0.2)
    figure.tight_layout()
    figure.savefig(output, dpi=180)
    print(f"Saved map plot to {output.resolve()}")
    if show:
        plt.show()
    plt.close(figure)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Plot a 2D Doom map from the text dumped by main.fpl."
    )
    parser.add_argument("dump", type=Path, help="text file containing the FPL output")
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        help="output image (default: the dump name with a .png suffix)",
    )
    parser.add_argument("--title", help="plot title (default: input file name)")
    parser.add_argument(
        "--show", action="store_true", help="also open the plot in a window"
    )
    args = parser.parse_args()

    output = args.output or args.dump.with_suffix(".png")
    try:
        vertices, linedefs = parse_dump(args.dump)
        plot_map(vertices, linedefs, output, args.title or args.dump.stem, args.show)
    except (OSError, ValueError, RuntimeError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
