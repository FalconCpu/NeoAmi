"""Look up hexadecimal PC samples using the nearest non-local assembler label."""

import argparse
from bisect import bisect_right
from collections import Counter
from pathlib import Path
import re
import sys


LABEL_LINE = re.compile(r"\s*([0-9a-fA-F]+):\s+(\S+)\s*")
HEX_ADDRESS = re.compile(r"(?:0[xX])?[0-9a-fA-F]+")


def parse_address(text):
    if not HEX_ADDRESS.fullmatch(text):
        raise ValueError(f"invalid hexadecimal PC address: {text!r}")
    address = int(text, 16)
    if address > 0xFFFFFFFF:
        raise ValueError(f"PC address exceeds 32 bits: {text!r}")
    return address


def load_labels(path):
    labels = {}
    for line_number, line in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
        if not line.strip():
            continue
        match = LABEL_LINE.fullmatch(line)
        if match is None:
            raise ValueError(f"{path}:{line_number}: invalid label entry")
        address = parse_address(match.group(1))
        name = match.group(2)
        if "." not in name:
            labels.setdefault(address, set()).add(name)
    if not labels:
        raise ValueError(f"{path}: no non-local labels")
    return sorted(labels), labels


def lookup(address, addresses, labels):
    index = bisect_right(addresses, address) - 1
    if index < 0:
        return None
    start = addresses[index]
    return start, sorted(labels[start])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--labels", type=Path, default=Path("asm.labels"),
                        help="assembler labels file (default: ./asm.labels)")
    parser.add_argument("--frequency", action="store_true",
                        help="group by label and sort by sample count (reads stdin until EOF)")
    parser.add_argument("pc", nargs="*", help="PC addresses in hexadecimal, with or without 0x")
    args = parser.parse_args()

    try:
        addresses, labels = load_labels(args.labels)
    except (OSError, UnicodeError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    if not args.pc and sys.stdin.isatty():
        print("Enter hexadecimal PC addresses, one per line; Ctrl-Z then Enter to finish.",
              file=sys.stderr)
    inputs = [args.pc] if args.pc else (line.split() for line in sys.stdin)
    found_input = False
    errors = False
    counts = Counter()
    for values in inputs:
        for value in values:
            found_input = True
            try:
                address = parse_address(value)
            except ValueError as exc:
                print(f"error: {exc}", file=sys.stderr)
                errors = True
                continue
            result = lookup(address, addresses, labels)
            if result is None:
                print(f"0x{address:08X}: no preceding non-local label",
                      file=sys.stderr if args.frequency else sys.stdout, flush=True)
                errors = True
            else:
                start, names = result
                if args.frequency:
                    counts[start] += 1
                else:
                    print(f"0x{address:08X}: {' | '.join(names)} + 0x{address - start:X}", flush=True)
    if not found_input:
        print("error: no PC addresses provided", file=sys.stderr)
        return 1
    if args.frequency and counts:
        total = sum(counts.values())
        print(" count  percent  label (matched samples)")
        for start, count in sorted(counts.items(), key=lambda item: (-item[1], item[0])):
            print(f"{count:6} {100 * count / total:7.2f}%  {' | '.join(sorted(labels[start]))}")
    return int(errors)


if __name__ == "__main__":
    sys.exit(main())
