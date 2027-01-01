"""Writes the sheets of frames of the particle fixtures beside this script, 8 columns by 4 rows, read from the top row:
sheet-colors.png (32 frames told apart by color: the first pure red, the last pure blue, the rest yellow to cyan, each with
its top quarter darker, so that a frame upside down is seen) and flame.png (a soft flame that flickers over its 32 frames).

    python make-sheets.py
"""
import colorsys
import math
import struct
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
COLUMNS, ROWS = 8, 4


def write_png(path, width, height, pixel):
    raw = bytearray()
    for y in range(height):
        raw.append(0)                          # each row unfiltered
        for x in range(width):
            raw += bytes(pixel(x, y))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
                     + chunk(b"IEND", b""))


def sheet(path, side, frame):
    def pixel(x, y):
        i = (y // side) * COLUMNS + x // side
        return frame(i, (x % side + 0.5) / side, (y % side + 0.5) / side)
    write_png(path, side * COLUMNS, side * ROWS, pixel)


def colors(i, u, v):
    if i == 0:
        rgb = (1.0, 0.0, 0.0)
    elif i == COLUMNS * ROWS - 1:
        rgb = (0.0, 0.0, 1.0)
    else:
        rgb = colorsys.hsv_to_rgb((60 + 120 * (i - 1) / 29) / 360, 1.0, 1.0)
    if v < 0.25:
        rgb = tuple(c * 0.4 for c in rgb)
    return [round(c * 255) for c in rgb] + [255]


def flame(i, u, v):
    # a tongue that is wide low down and narrows to its tip, swaying and reaching by the frame
    t = i / (COLUMNS * ROWS) * math.tau
    up = 1.0 - v                                # 0 at the foot of the frame, 1 at its top
    reach = 0.82 + 0.10 * math.sin(3 * t) + 0.05 * math.sin(7 * t + 1.0)
    h = min(max((up - 0.06) / reach, 0.0), 1.0)
    sway = h * h * (0.16 * math.sin(2 * t + 5.0 * h) + 0.07 * math.sin(5 * t - 9.0 * h))
    half = 0.27 * math.sqrt(max(h, 0.0) * 4.0) * (1.0 - h) + 0.03 * math.sin(4 * t + 14.0 * h) * h
    across = abs(u - 0.5 - sway) / max(half, 1e-3)
    body = max(0.0, 1.0 - across * across) if 0.0 < h < 1.0 else 0.0
    alpha = body * body * (3 - 2 * body) * min(1.0, (1.0 - h) * 1.6)
    core = max(0.0, 1.0 - across * 1.6) * max(0.0, 1.0 - h * 1.4)
    rgb = (1.0, 0.42 + 0.5 * core + 0.2 * (1 - h), 0.08 + 0.75 * core)
    return [round(min(c, 1.0) * 255) for c in rgb] + [round(alpha * 255)]


sheet(HERE / "sheet-colors.png", 32, colors)
sheet(HERE / "flame.png", 64, flame)
