"""W446: how many pixels of the scene differ between two shots (BMP data that --shot writes, whatever the file's name).

usage: python shotdiff.py A B [--tol N]

The rows 110..619 are compared (the scene): the banner of world problems on top and the hint panel at the bottom left are the window's
chrome, which fades by the wall clock and is not what the shot checks. Prints "differing=<n> of <total>" and exits 0.
Exit codes are decided by the caller; the numbers are on stdout.
"""
import struct, sys

TOP, BOTTOM = 110, 620

def scene(path):
    b = open(path, 'rb').read()
    off = struct.unpack_from('<I', b, 10)[0]
    w, h = struct.unpack_from('<ii', b, 18)
    bpp = struct.unpack_from('<H', b, 28)[0] // 8
    top_down = h < 0
    h = abs(h)
    stride = (w * bpp + 3) // 4 * 4
    rows = []
    for y in range(TOP, min(BOTTOM, h)):
        sy = y if top_down else h - 1 - y
        rows.append(b[off + sy * stride: off + sy * stride + w * bpp])
    return rows, w, bpp

tol = int(sys.argv[sys.argv.index('--tol') + 1]) if '--tol' in sys.argv else 0   # W567: a pixel differs when a channel differs by more than tol (of 255)
a, w, bpp = scene(sys.argv[1])
b, _, _ = scene(sys.argv[2])
differing = 0
for ra, rb in zip(a, b):
    if ra == rb:
        continue
    for x in range(w):
        pa, pb = ra[x * bpp:x * bpp + bpp], rb[x * bpp:x * bpp + bpp]
        if pa != pb and (tol == 0 or max(abs(p - q) for p, q in zip(pa, pb)) > tol):
            differing += 1
print("differing=%d of %d" % (differing, len(a) * w))
