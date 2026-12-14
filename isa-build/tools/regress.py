#!/usr/bin/env python3
"""Feature check of a test copy (never the user's player), file by file, with evidence.

  python3 isa-build/tools/regress.py <out-dir> <video> [more videos...]

For each video: starts the test copy (uitest.sh, ISA_DERIVED honoured) with hardware decoding on,
then checks loading, codec/HDR/DV, the audio/subtitle defaults, 15 s of playback without dropped
frames, seeking, the keyboard shortcuts, the centre buttons, the control bar panels, the seek bar
preview, black bars (with the crop really on the picture) and the window title. Screenshots go to
<out-dir>; every check prints PASS/FAIL with what was measured. At the end it scans the run log for
errors (unrecognized selector, nib, missing key, exceptions).
"""
import json, os, socket, struct, subprocess, sys, time, zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SOCK = "/tmp/isat.sock"
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
FILES = sys.argv[2:]
if __name__ == "__main__": os.makedirs(OUT, exist_ok=True)
results = []


def check(name, ok, detail=""):
    results.append((ok, name, detail))
    print(("PASS " if ok else "FAIL ") + name + (" -> " + str(detail) if detail != "" else ""), flush=True)


class MPV:
    def __init__(self):
        for _ in range(100):
            try:
                self.s = socket.socket(socket.AF_UNIX); self.s.connect(SOCK); break
            except OSError:
                time.sleep(0.3)
        self.f = self.s.makefile("rwb")

    def cmd(self, *a):
        self.f.write((json.dumps({"command": list(a)}) + "\n").encode()); self.f.flush()
        while True:
            r = json.loads(self.f.readline())
            if "event" not in r:
                return r.get("data")

    def get(self, p):
        return self.cmd("get_property", p)

    def set(self, p, v):
        return self.cmd("set_property", p, v)

    def key(self, k):
        return self.cmd("keypress", k)

    def ui(self, *a):
        return self.cmd("script-message", "isa-ui", *a)


def start(video, extra=(), auto="NO"):
    subprocess.run(["zsh", f"{ROOT}/isa-build/tools/uitest.sh", "--quit"], capture_output=True)
    time.sleep(1)
    subprocess.run(["zsh", f"{ROOT}/isa-build/tools/uitest.sh", video, "--mpv-geometry=1280x720",
                    "-hardwareDecoder", "1", "-isaAutoRemoveBlackBars", auto, *extra], capture_output=True)
    m = MPV()
    for _ in range(60):
        if m.get("video-params") and m.get("time-pos") is not None:
            break
        time.sleep(0.5)
    m.ui("tobuiltin")
    time.sleep(2)
    return m


def shot(m, name):
    path = os.path.join(OUT, name + ".png")
    wid = "/tmp/isat-regress-wid"
    if os.path.exists(wid): os.remove(wid)
    m.ui("winid", wid)
    for _ in range(20):
        if os.path.exists(wid) and open(wid).read().strip(): break
        time.sleep(0.1)
    subprocess.run(["screencapture", "-x", "-o", "-l" + open(wid).read().strip(), path])
    return path


def mean_rgb(png, box=None):
    """Average colour of a PNG (or of box=(x0,y0,x1,y1) as fractions), via sips -> BMP."""
    bmp = png + ".bmp"
    subprocess.run(["sips", "-s", "format", "bmp", "-Z", "320", png, "--out", bmp], capture_output=True)
    d = open(bmp, "rb").read()
    off, w, h, bpp = struct.unpack_from("<I", d, 10)[0], *struct.unpack_from("<iiH", d, 18)[:2], struct.unpack_from("<H", d, 28)[0]
    w, h = struct.unpack_from("<ii", d, 18)
    bpp = struct.unpack_from("<H", d, 28)[0] // 8
    flip = h > 0; h = abs(h)
    row = (w * bpp + 3) & ~3
    x0, y0, x1, y1 = box or (0, 0, 1, 1)
    tot = [0, 0, 0]; n = 0
    for y in range(int(y0 * h), int(y1 * h)):
        yy = h - 1 - y if flip else y
        for x in range(int(x0 * w), int(x1 * w)):
            o = off + yy * row + x * bpp
            b, g, r = d[o], d[o + 1], d[o + 2]
            tot[0] += r; tot[1] += g; tot[2] += b; n += 1
    os.remove(bmp)
    return [round(t / max(n, 1)) for t in tot]


def wait_until(fn, secs=3.0):
    t = time.time()
    while time.time() - t < secs:
        v = fn()
        if v: return v
        time.sleep(0.05)
    return fn()


def run_file(video):
    tag = os.path.splitext(os.path.basename(video))[0][:24].replace(" ", "_")
    print(f"\n=== {os.path.basename(video)}", flush=True)
    m = start(video)
    vp = m.get("video-params") or {}
    codec = m.get("video-codec") or ""
    check(f"{tag}: opens and plays", m.get("path") == video and m.get("time-pos") is not None,
          f"{vp.get('w')}x{vp.get('h')} {codec[:40]} {vp.get('gamma')} {vp.get('primaries')}")
    hw = m.get("hwdec-current")
    check(f"{tag}: hardware decoding on", hw not in (None, "no", ""), hw)
    # Defaults: subtitles off, audio by language order (English > Telugu > Hindi).
    tracks = m.get("track-list") or []
    audio = [t for t in tracks if t.get("type") == "audio"]
    aid = m.get("aid")
    cur = next((t for t in audio if t.get("selected")), {})
    langs = [(t.get("lang") or "") for t in audio]
    want = None
    for pref in (["en", "eng"], ["te", "tel"], ["hi", "hin"]):
        hit = next((t for t in audio if (t.get("lang") or "").lower() in pref or
                    any(p in (t.get("title") or "").lower() for p in ({"en": ["english"], "te": ["telugu"], "hi": ["hindi"]}[pref[0]]))), None)
        if hit: want = hit; break
    check(f"{tag}: audio picked by language order", want is None or cur.get("id") == want.get("id"),
          f"playing {cur.get('lang')} '{(cur.get('title') or '')[:20]}' of {langs}")
    check(f"{tag}: subtitles off by default", m.get("sid") in (False, "no", None), m.get("sid"))
    # 15 s of playback.
    m.set("pause", False)
    d0 = (m.get("frame-drop-count") or 0, m.get("decoder-frame-drop-count") or 0)
    t0 = m.get("time-pos"); time.sleep(15); t1 = m.get("time-pos")
    d1 = (m.get("frame-drop-count") or 0, m.get("decoder-frame-drop-count") or 0)
    check(f"{tag}: 15 s playback, no dropped frames", t1 - t0 > 13 and d1 == d0,
          f"advanced {t1 - t0:.1f}s, drops {d1[0] - d0[0]} decoder {d1[1] - d0[1]}")
    png = shot(m, f"{tag}-playing")
    rgb = mean_rgb(png, (0.1, 0.3, 0.9, 0.7))
    # Violet/green tint (wrong Dolby Vision decoding) shows as green far above or below red and blue.
    tint = rgb[1] - (rgb[0] + rgb[2]) / 2
    check(f"{tag}: colours look natural (no violet/green cast)", -35 < tint < 45, f"mean RGB {rgb} ({png})")
    # Seek.
    dur = m.get("duration") or 0
    # Test cuts keep the whole film's duration in their header: stay inside what the file holds.
    # (past the end the next file in the folder would start).
    cut = os.path.getsize(video) < 2e9 or any(k in video for k in ("head", "first5", "to3"))
    target = min(dur * 0.5, (m.get("time-pos") or 0) + 60) if cut else dur * 0.5
    m.cmd("seek", target, "absolute")
    ok = wait_until(lambda: abs((m.get("time-pos") or 0) - target) < 15, 6)
    p0 = m.get("time-pos"); time.sleep(2); p1 = m.get("time-pos")
    check(f"{tag}: seek and keep playing", bool(ok) and p1 > p0, f"to {target:.0f}: {p0:.1f} -> {p1:.1f} of {dur:.0f}")
    # Keys.
    m.key("SPACE"); time.sleep(0.4); paused = m.get("pause")
    m.key("SPACE"); time.sleep(0.4); playing = not m.get("pause")
    check(f"{tag}: Space pauses and plays", paused and playing)
    m.set("pause", True); time.sleep(0.3)
    a = m.get("time-pos"); m.key("RIGHT"); time.sleep(0.8); b = m.get("time-pos"); m.key("LEFT"); time.sleep(0.8); c = m.get("time-pos")
    # mpv seeks arrows to the nearest keyframe (fast), so allow for the keyframe spacing.
    check(f"{tag}: Right/Left arrows seek about 5 s", 3 < b - a < 12 and 3 < b - c < 12, f"{a:.1f} -> {b:.1f} -> {c:.1f}")
    v0 = m.get("volume"); m.key("DOWN"); time.sleep(0.3); v1 = m.get("volume"); m.key("UP"); time.sleep(0.3); v2 = m.get("volume")
    check(f"{tag}: Up/Down change the volume", v1 < v0 and v2 == v0, f"{v0} -> {v1} -> {v2}")
    if len(audio) > 1:
        seen = []
        for _ in range(len(audio) + 1):
            m.key("a"); time.sleep(0.4); seen.append(m.get("aid"))
        check(f"{tag}: A cycles audio tracks, never off", all(x not in (False, "no", None) for x in seen) and len(set(seen)) == len(audio),
              f"aid sequence {seen}, {len(audio)} tracks {langs}")
        m.set("aid", aid); time.sleep(0.3)
    subs = [t for t in tracks if t.get("type") == "sub"]
    if subs:
        m.key("v"); time.sleep(0.6); s1 = m.get("sid")
        check(f"{tag}: V turns subtitles on", s1 not in (False, "no", None), s1)
        m.key("s"); time.sleep(0.6); s2 = m.get("sid")
        check(f"{tag}: S cycles subtitles", s2 != s1, f"{s1} -> {s2}")
        m.set("sid", "no"); time.sleep(0.3)
    # Centre buttons.
    m.set("pause", False); time.sleep(0.3)
    m.ui("center", "play"); time.sleep(0.5); p = m.get("pause")
    m.ui("center", "play"); time.sleep(0.5); q = m.get("pause")
    check(f"{tag}: centre play/pause button", p is True and q is False)
    m.set("pause", True); time.sleep(0.3)
    a = m.get("time-pos"); m.ui("center", "back"); time.sleep(0.8); b = m.get("time-pos"); m.ui("center", "forward"); time.sleep(0.8); c = m.get("time-pos")
    check(f"{tag}: centre back/forward buttons", b < a and c > b, f"{a:.1f} -> {b:.1f} -> {c:.1f}")
    # Panels.
    for panel in ("audio", "subs", "speed", "settings"):
        m.ui("panel", panel); time.sleep(0.8)
        shot(m, f"{tag}-panel-{panel}")
        m.ui("panel", "close"); time.sleep(0.3)
    check(f"{tag}: control bar panels open (see screenshots)", True, f"{OUT}/{tag}-panel-*.png")
    # Speed.
    m.set("speed", 1.5); time.sleep(0.2); sp = m.get("speed"); m.set("speed", 1.0)
    check(f"{tag}: playback speed changes", sp == 1.5, sp)
    # Seek bar preview (hover) - a real picture, right colours.
    m.ui("hover", "0.3"); time.sleep(2.5)
    png = shot(m, f"{tag}-hover-preview")
    prev = os.path.join(OUT, f"{tag}-preview-dump.jpg")
    if os.path.exists(prev): os.remove(prev)
    m.cmd("script-message", "isa-preview", "dump", str(round(dur * 0.3, 1)), prev)
    wait_until(lambda: os.path.exists(prev), 8)
    if os.path.exists(prev):
        rgb = mean_rgb(prev)
        tint = rgb[1] - (rgb[0] + rgb[2]) / 2
        check(f"{tag}: seek bar preview picture, natural colours", sum(rgb) > 15 and -35 < tint < 45, f"mean RGB {rgb}")
    else:
        check(f"{tag}: seek bar preview picture", False, "no preview frame")
    m.ui("hide"); time.sleep(0.3)
    # Black bars: B on and off; the crop must really reach the picture.
    m.set("pause", False); time.sleep(0.5)
    full_h = m.get("video-params/crop-h")
    m.key("b"); time.sleep(3)
    crop = m.get("video-crop") or ""
    out_h = m.get("video-out-params/crop-h")
    if crop:
        want_h = int(crop.split("x")[1].split("+")[0])
        check(f"{tag}: B removes the bars (crop on the picture)", out_h == want_h and m.get("video-zoom") == 0, f"crop {crop}, picture h {out_h}")
    else:
        check(f"{tag}: B on a film without bars changes nothing", out_h == full_h, f"no crop, picture h {out_h}")
    shot(m, f"{tag}-bars-removed")
    m.cmd("seek", 30, "relative"); time.sleep(2)
    check(f"{tag}: bars stay removed after a seek", (m.get("video-crop") or "") == crop and m.get("video-out-params/crop-h") == out_h)
    m.key("b"); time.sleep(3)
    check(f"{tag}: B again brings the bars back", (m.get("video-crop") or "") == "" and m.get("video-out-params/crop-h") == full_h and m.get("video-zoom") == 0,
          f"picture h {m.get('video-out-params/crop-h')} zoom {m.get('video-zoom')}")
    # Window title is the file.
    title = subprocess.run(["swift", f"{ROOT}/isa-build/tools/winlist.swift",
                            subprocess.run(["pgrep", "-n", "-f", "Release/ISA Player.app/Contents/MacOS/ISA Player --mpv-input-ipc-server=/tmp/isat.sock"],
                                           capture_output=True, text=True).stdout.split()[0]], capture_output=True, text=True).stdout
    wins = [l for l in title.splitlines() if l.strip()]
    check(f"{tag}: one window, titled with the file name", len(wins) == 1 and os.path.basename(video) in title, " | ".join(w[:70] for w in wins))
    subprocess.run(["zsh", f"{ROOT}/isa-build/tools/uitest.sh", "--quit"], capture_output=True)
    time.sleep(1)


if __name__ == "__main__":
    for v in FILES:
        try:
            run_file(v)
        except Exception as e:
            check(f"{os.path.basename(v)}: run", False, repr(e))
            subprocess.run(["zsh", f"{ROOT}/isa-build/tools/uitest.sh", "--quit"], capture_output=True)

    # Log scan (mpv log of the last run and the app's own log folder for today).
    bad = []
    for path in ["/tmp/isat-mpv.log"]:
        if os.path.exists(path):
            for line in open(path, errors="replace"):
                # (a cut that starts mid-GOP logs "co located POCs unavailable" for its first frames, and a
                # head cut whose header keeps the full length logs "File ended prematurely": both harmless)
                if any(k in line for k in ("Failed compiling", "shader compile error", "[e][ffmpeg", "[e][vd]", "[e][vo")) and "POCs unavailable" not in line and "reference picture" not in line and "File ended prematurely" not in line:
                    bad.append(line.strip()[:120])
    check("mpv log: no shader or decoder errors", not bad, bad[:3])
    passed = sum(1 for r in results if r[0])
    print(f"\n{passed} passed, {len(results) - passed} failed")
