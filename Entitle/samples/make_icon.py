#!/usr/bin/env python3
"""Generates the Entitle app icon (1024x1024 PNG, no alpha) with no third-party libraries."""
import math
import struct
import sys
import zlib

SIZE = 1024


def smoothstep(edge0, edge1, x):
    if edge0 == edge1:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a + (b - a) * t


def sd_box(px, py, cx, cy, half_w, half_h, radius):
    dx = abs(px - cx) - (half_w - radius)
    dy = abs(py - cy) - (half_h - radius)
    outside = math.hypot(max(dx, 0.0), max(dy, 0.0))
    inside = min(max(dx, dy), 0.0)
    return outside + inside - radius


def icon_pixel(x, y):
    # Deep navy background with a soft blue glow behind the key ring.
    r, g, b = (0.043, 0.051, 0.071)
    glow = 1.0 - smoothstep(-1.4, 1.4, math.hypot(x - 420.0, y - 500.0) - 430.0)
    r = mix(r, 0.13, glow)
    g = mix(g, 0.27, glow)
    b = mix(b, 0.60, glow)

    white = (0.97, 0.98, 1.0)
    coverage = 0.0

    # Key ring.
    ring_d = abs(math.hypot(x - 360.0, y - 500.0) - 130.0) - 32.0
    coverage = max(coverage, 1.0 - smoothstep(-1.2, 1.2, ring_d))

    # Key shaft.
    shaft_d = sd_box(x, y, 640.0, 500.0, 165.0, 38.0, 16.0)
    coverage = max(coverage, 1.0 - smoothstep(-1.2, 1.2, shaft_d))

    # Key teeth.
    tooth1 = sd_box(x, y, 646.0, 574.0, 27.0, 80.0, 9.0)
    tooth2 = sd_box(x, y, 740.0, 560.0, 27.0, 66.0, 9.0)
    coverage = max(coverage, 1.0 - smoothstep(-1.2, 1.2, min(tooth1, tooth2)))

    r = mix(r, white[0], coverage)
    g = mix(g, white[1], coverage)
    b = mix(b, white[2], coverage)

    return (
        int(max(0.0, min(1.0, r)) * 255),
        int(max(0.0, min(1.0, g)) * 255),
        int(max(0.0, min(1.0, b)) * 255),
    )


def write_png(path, rows):
    raw = b"".join(b"\x00" + bytes(row) for row in rows)

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as handle:
        handle.write(png)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "AppIcon.png"
    rows = []
    for y in range(SIZE):
        row = []
        for x in range(SIZE):
            row.extend(icon_pixel(x + 0.5, y + 0.5))
        rows.append(row)
    write_png(out, rows)
    print("wrote", out)


if __name__ == "__main__":
    main()
