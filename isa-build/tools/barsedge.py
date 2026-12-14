#!/usr/bin/env python3
"""Black-bar edge cases on the test copy (ISA_DERIVED=build-test.noindex):
B in the first second, a film without bars, a pillarboxed film, full-screen toggle with bars removed,
subtitles on with bars removed, and the next file in the folder (auto-remove on).
  python3 barsedge.py <letterboxed> <no-bars film with subs> <pillarboxed>"""
import sys, time
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from regress import MPV, start, check, wait_until
import regress

def crop_state(m):
    crop = m.get("video-crop") or ""
    out_h, out_w = m.get("video-out-params/crop-h"), m.get("video-out-params/crop-w")
    return crop, out_w, out_h

def on_picture(m):
    crop, w, h = crop_state(m)
    if not crop:
        return False
    cw, ch = crop.split("+")[0].split("x")
    return int(cw) == w and int(ch) == h and m.get("video-zoom") == 0

LB, NOBARS, PILLAR = sys.argv[1:4]

# 1. B in the first second of a letterboxed film.
m = start(LB, ["--mpv-start=0"])
m.set("time-pos", 0); m.ui("bars")
ok = wait_until(lambda: on_picture(m), 6)
check("B pressed in the first second removes the bars", ok, crop_state(m))
# 2. Full screen and back keeps the bars removed.
m.ui("fullscreen"); time.sleep(4)
check("full screen keeps the bars removed", on_picture(m) and m.get("fullscreen"), crop_state(m))
m.ui("fullscreen"); time.sleep(4)
check("leaving full screen keeps the bars removed", on_picture(m) and not m.get("fullscreen"), crop_state(m))
m.ui("bars")
whole = lambda: not (m.get("video-crop") or "") and m.get("video-out-params/crop-h") == m.get("video-params/h") and m.get("video-zoom") == 0
check("B again brings them back", wait_until(whole, 4), crop_state(m))

# 3. A film without bars: B changes nothing visible.
m = start(NOBARS)
full = m.get("video-params/crop-h")
m.ui("bars"); time.sleep(5)
crop, w, h = crop_state(m)
check("B on a film without bars leaves the picture whole", h == full or (crop and on_picture(m) and abs(h - full) <= full * 0.03),
      (crop, w, h, full))
# 4. Subtitles on with bars removed: text still drawn.
m.set("sid", 1); m.set("pause", False)
ok = wait_until(lambda: bool(m.get("sub-text")), 40)
check("subtitles show with B on", ok, repr((m.get("sub-text") or "")[:50]))
m.ui("bars"); time.sleep(2)

# 5. Pillarboxed film: B removes the side bars.
m = start(PILLAR)
m.ui("bars")
ok = wait_until(lambda: on_picture(m), 8)
crop, w, h = crop_state(m)
check("pillarbox: B removes the side bars", ok and w is not None and w < 1900, (crop, w, h))
m.ui("bars"); time.sleep(2)

# 6. Next file with auto-remove on: the letterboxed film opens with bars already removed.
m = start(PILLAR, auto="YES")
m.cmd("loadfile", LB)
lb_crop = lambda: (m.get("path") or "").endswith(LB.rsplit("/", 1)[1]) and m.get("video-params/w") == 3840 \
    and (m.get("video-crop") or "").startswith("3840x") and on_picture(m)
ok = wait_until(lb_crop, 15)
check("next file opens with bars removed (auto-remove on)", ok, (m.get("path") or "")[-30:] + " " + str(crop_state(m)))
m.ui("bars"); time.sleep(1)
import subprocess
subprocess.run(["zsh", f"{regress.ROOT}/isa-build/tools/uitest.sh", "--quit"], capture_output=True)
print(f"{sum(r[0] for r in regress.results)} passed, {sum(not r[0] for r in regress.results)} failed")
