# Frame-by-frame check of the black bar zoom in a running test copy (uitest.sh).
# Usage: python3 zoomprobe.py [seconds]   -> toggles bars once and prints every drawn frame's
# picture height/width on screen, flagging frames that jump or go black.
import json, socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/isat.sock"); f = s.makefile("rwb")
def cmd(*a):
    f.write((json.dumps({"command": list(a)}) + "\n").encode()); f.flush()
    while True:
        r = json.loads(f.readline())
        if "event" not in r: return r.get("data")
path = "/tmp/isat-probe.txt"
cmd("script-message", "isa-ui", "probe", path); time.sleep(0.3)
cmd("script-message", "isa-ui", "bars")
time.sleep(float(sys.argv[1]) if len(sys.argv) > 1 else 3)
cmd("script-message", "isa-ui", "probe", "off"); time.sleep(0.3)
rows = [l.split() for l in open(path).read().splitlines() if l.strip()]
t0 = float(rows[0][0]); prev = None; out = []; bad = 0
for r in rows:
    t = float(r[0]) - t0; W, H, lo, hi, l, rt = map(int, r[1:])
    ph = hi - lo + 1 if lo >= 0 else 0; pw = rt - l + 1 if l >= 0 else 0
    key = (W, H, ph, pw)
    flag = ""
    if ph == 0 or pw == 0: flag = "  <-- BLACK"; bad += 1
    if key != prev: out.append("%.3f win %dx%d picture %dx%d%s" % (t, W, H, pw, ph, flag))
    prev = key
print("\n".join(out)); print("frames", len(rows), "black", bad)
# Frame rate and evenness while the picture size changes.
sizes = [(float(r[0]) - t0, int(r[4]) - int(r[3])) for r in rows]
moving = [i for i in range(1, len(sizes)) if abs(sizes[i][1] - sizes[i-1][1]) > 2]
if moving:
    a, b = moving[0] - 1, moving[-1]
    span = sizes[b][0] - sizes[a][0]
    steps = [sizes[i][1] - sizes[i-1][1] for i in range(a + 1, b + 1)]
    back = sum(1 for x in steps if x * (sizes[b][1] - sizes[a][1]) < -2)
    gaps = [sizes[i][0] - sizes[i-1][0] for i in range(a + 1, b + 1)]
    print("animation %.2fs, %d frames (%.0f per second), longest gap %.0f ms, backward steps %d" % (span, b - a, (b - a) / max(span, 1e-3), max(gaps) * 1000, back))
