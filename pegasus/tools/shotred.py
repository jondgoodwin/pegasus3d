"""W751: how many pixels of a shot (BMP data that --shot writes, whatever the file's name) are not red, in rows Y0..Y1.

usage: python shotred.py FILE Y0 Y1

A pixel is red when its red is over 20 levels above both its green and its blue. Prints "notred=<n> of <total>" and exits 0.
"""
import struct, sys

b = open(sys.argv[1], 'rb').read()
off = struct.unpack_from('<I', b, 10)[0]
w, h = struct.unpack_from('<ii', b, 18)
bpp = struct.unpack_from('<H', b, 28)[0] // 8
top_down = h < 0
h = abs(h)
stride = (w * bpp + 3) // 4 * 4
count = total = 0
for y in range(int(sys.argv[2]), min(int(sys.argv[3]), h)):
    at = off + (y if top_down else h - 1 - y) * stride
    for x in range(w):
        blue, green, red = b[at + x * bpp], b[at + x * bpp + 1], b[at + x * bpp + 2]
        total += 1
        if not (red > green + 20 and red > blue + 20):
            count += 1
print(f"notred={count} of {total}")
