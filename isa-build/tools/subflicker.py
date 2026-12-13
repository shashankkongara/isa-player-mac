#!/usr/bin/env python3
# Reads a subtitle probe recording (script-message isa-ui subprobe <file>) and lists every drawn
# frame: wall time, playback time, how many subtitle-white pixels are in the lower part of the
# picture, and the subtitle text mpv reported. Marks frames where the amount of text jumps.
#   python3 subflicker.py <probe.bin>                 list frames
#   python3 subflicker.py <probe.bin> png <dir> a b   also write frames a..b as PNG files
import sys, zlib, struct, os

def frames(path):
    with open(path, "rb") as f:
        while True:
            line = f.readline()
            if not line: return
            if not line.startswith(b"ISAF "): raise SystemExit("bad header %r" % line[:40])
            _, wall, pos, w, h, n = line.split()
            w, h, n = int(w), int(h), int(n)
            text = f.read(n).decode("utf8", "replace")
            data = f.read(w * h)
            if len(data) < w * h: return
            yield float(wall), float(pos), w, h, text, data

def png(path, w, h, data):
    # rows are stored bottom-up in the recording
    raw = b"".join(b"\0" + data[y * w:(y + 1) * w] for y in range(h - 1, -1, -1))
    def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(raw, 1)) + chunk(b"IEND", b""))

path = sys.argv[1]
dump = len(sys.argv) > 2 and sys.argv[2] == "png"
if dump:
    out, a, b = sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
    os.makedirs(out, exist_ok=True)
# Subtitle letters are white with a black outline: count places where a white pixel sits two pixels
# from a black one. Film pictures almost never have such hard edges, so this counts text only.
hi = bytes(1 if v >= 225 else 0 for v in range(256))
lo = bytes(1 if v <= 45 else 0 for v in range(256))
def edges(data):
    a = int.from_bytes(data.translate(hi), "big")
    b = int.from_bytes(data.translate(lo), "big")
    return bin(a & (b >> 16)).count("1") + bin(a & (b << 16)).count("1")
prev = None
t0 = None
marks = []      # frame numbers where the amount of text jumped
turns = []      # frame numbers where mpv's subtitle text changed
last_text = None
count = 0
for i, (wall, pos, w, h, text, data) in enumerate(frames(path)):
    if t0 is None: t0 = wall
    white = edges(data)
    mark = ""
    if prev is not None and abs(white - prev) > max(40, 0.15 * max(white, prev)):
        mark = "  <-- change"
        marks.append(i)
    if last_text is not None and text != last_text: turns.append(i)
    last_text = text
    count += 1
    print("%5d %8.3f %9.3f %6d  %s%s" % (i, wall - t0, pos, white, text[:60], mark))
    prev = white
    if dump and a <= i <= b: png(os.path.join(out, "f%05d.png" % i), w, h, data)

# A clean subtitle change is ONE jump (line appears, disappears or is replaced). Two jumps within
# three frames, close to a change of the subtitle text, mean a frame in between was drawn wrong
# (half a line, old letters, or a blank). Jumps away from a text change are the film itself
# (titles, cuts) and are not counted.
def near_turn(i): return any(-2 <= i - t <= 6 for t in turns)
bad = [b for a, b in zip(marks, marks[1:]) if b - a <= 3 and near_turn(b)]
print("frames %d, subtitle changes %d, suspect frames %d%s" % (count, len(turns), len(bad),
      (": " + " ".join(str(b - 1) for b in bad)) if bad else ""))
