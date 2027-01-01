"""W753: the mean colour of a box of a shot (BMP data that --shot writes, whatever the file's name).

usage: python shotmean.py FILE X0 Y0 X1 Y1

Prints "red=<r> green=<g> blue=<b>", each 0 to 255, and exits 0.
"""
import struct, sys

b = open(sys.argv[1], 'rb').read()
off = struct.unpack_from('<I', b, 10)[0]
w, h = struct.unpack_from('<ii', b, 18)
bpp = struct.unpack_from('<H', b, 28)[0] // 8
top_down = h < 0
h = abs(h)
stride = (w * bpp + 3) // 4 * 4
x0, y0, x1, y1 = (int(v) for v in sys.argv[2:6])
sums = [0, 0, 0]
count = 0
for y in range(y0, min(y1, h)):
    at = off + (y if top_down else h - 1 - y) * stride
    for x in range(x0, min(x1, w)):
        blue, green, red = b[at + x * bpp], b[at + x * bpp + 1], b[at + x * bpp + 2]
        sums = [sums[0] + red, sums[1] + green, sums[2] + blue]
        count += 1
print("red=%.1f green=%.1f blue=%.1f" % tuple(s / count for s in sums))
