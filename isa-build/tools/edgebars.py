#!/usr/bin/env python3
"""Counts black rows at the top and bottom of a window capture (a band of black = bars on screen).
Prints "<top> <bottom> <height>". Converts with sips to BMP; no other libraries."""
import os, struct, subprocess, sys, tempfile
src = sys.argv[1]
d = tempfile.mkdtemp(); bmp = os.path.join(d, "f.bmp")
subprocess.run(["sips", "-s", "format", "bmp", "--resampleWidth", "480", src, "--out", bmp], capture_output=True)
b = open(bmp, "rb").read()
off = struct.unpack_from("<I", b, 10)[0]; w, h = struct.unpack_from("<ii", b, 18); bpp = struct.unpack_from("<H", b, 28)[0] // 8
stride = (w * bpp + 3) & ~3; flip = h > 0; h = abs(h)
def row_dark(y):
    r = (h - 1 - y) if flip else y
    base = off + r * stride
    # ignore the outer 10% on each side (rounded corners, OSD)
    xs = range(w // 10, w - w // 10, 4)
    return all(max(b[base + x * bpp], b[base + x * bpp + 1], b[base + x * bpp + 2]) < 12 for x in xs)
top = 0
while top < h and row_dark(top): top += 1
bot = 0
while bot < h and row_dark(h - 1 - bot): bot += 1
print(top, bot, h)
