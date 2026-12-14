#!/usr/bin/env python3
"""Subtitle features in a test copy, with evidence:

  python3 isa-build/tools/subcheck.py <out-dir> <japanese-code-video e.g. bkd-322-first5min.mp4> <video with embedded subs>

- Subtitlecat: search for the file's code, only that exact code in the results, load all; the
  loaded tracks have English text.
- On-device generation (Apple): starts, makes English lines for the Japanese audio.
- Embedded subtitles: V turns them on, text shows, screenshot.
- Subtitle Style: presets apply (sub-font-size / back colour change), screenshot.
- Clear Saved Subtitles: the saved count goes to zero.
"""
import json, os, re, socket, subprocess, sys, time
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT, JAV, EMB = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(OUT, exist_ok=True)
SOCK = "/tmp/isat.sock"
results = []
LOG = "/tmp/isa-autosubs.log"


def check(name, ok, detail=""):
    results.append(ok)
    print(("PASS " if ok else "FAIL ") + name + (" -> " + str(detail) if detail != "" else ""), flush=True)


def start(video, *extra):
    subprocess.run(["zsh", f"{ROOT}/isa-build/tools/uitest.sh", "--quit"], capture_output=True); time.sleep(1)
    subprocess.run(["zsh", f"{ROOT}/isa-build/tools/uitest.sh", video, "--mpv-geometry=1280x720", "-isaAutoRemoveBlackBars", "NO", *extra], capture_output=True)
    for _ in range(100):
        try:
            s = socket.socket(socket.AF_UNIX); s.connect(SOCK); break
        except OSError: time.sleep(0.3)
    f = s.makefile("rwb")
    def cmd(*a):
        f.write((json.dumps({"command": list(a)}) + "\n").encode()); f.flush()
        while True:
            r = json.loads(f.readline())
            if "event" not in r: return r.get("data")
    for _ in range(60):
        if cmd("get_property", "time-pos") is not None: break
        time.sleep(0.5)
    cmd("script-message", "isa-ui", "tobuiltin"); time.sleep(2)
    return cmd


def shot(cmd, name):
    p = os.path.join(OUT, name + ".png"); w = "/tmp/isat-sub-wid"
    if os.path.exists(w): os.remove(w)
    cmd("script-message", "isa-ui", "winid", w); time.sleep(0.4)
    subprocess.run(["screencapture", "-x", "-o", "-l" + open(w).read().strip(), p]); return p


def subs(cmd):
    return [t for t in (cmd("get_property", "track-list") or []) if t.get("type") == "sub"]


def english(text):
    words = re.findall(r"[A-Za-z']+", text or "")
    return len(words) >= 2 and not re.search(r"[぀-ヿ一-鿿]", text or "")


code = re.search(r"([A-Za-z]{2,6})-?(\d{2,5})", os.path.basename(JAV))
code = f"{code.group(1).upper()}-{code.group(2)}"

# --- Subtitlecat
cmd = start(JAV)
open(LOG, "a").close(); mark = os.path.getsize(LOG)
before = len(subs(cmd))
cmd("script-message", "isa-subcat", "search")
found = None
for _ in range(60):
    tail = open(LOG, errors="replace").read()[mark:]
    m = re.search(r"subtitlecat (\d+) matches: (.*)", tail)
    if m: found = m; break
    if "subtitlecat" in tail and ("failed" in tail or "error" in tail.lower()): break
    time.sleep(1)
if found:
    titles = found.group(2)
    codes = set(c.upper() for c in re.findall(r"[A-Za-z]{2,6}-\d{2,5}", titles))
    check("Subtitlecat: search finds this film", int(found.group(1)) > 0, f"{found.group(1)} matches")
    check(f"Subtitlecat: only {code} in the results (not other numbers)", codes <= {code}, codes)
    cmd("script-message", "isa-subcat", "pick", "all")
    for _ in range(60):
        if len(subs(cmd)) > before: break
        time.sleep(1)
    time.sleep(3)
    new = subs(cmd)[before:]
    check("Subtitlecat: load all adds the tracks", len(new) >= 1, [t.get("title") for t in new][:4])
    if new:
        cmd("set_property", "sid", new[0]["id"]); cmd("set_property", "pause", False)
        text = ""
        for _ in range(40):
            text = cmd("get_property", "sub-text") or ""
            if text.strip(): break
            time.sleep(1)
        check("Subtitlecat: subtitles are English text on screen", english(text), repr(text[:60]))
        shot(cmd, "subtitlecat-on")
else:
    check("Subtitlecat: search answered", False, open(LOG, errors="replace").read()[mark:][-300:])

# --- On-device generation (Apple), Japanese audio -> English
cmd("set_property", "sid", "no"); mark = os.path.getsize(LOG)
cmd("seek", 60, "absolute"); cmd("set_property", "pause", False)
cmd("script-message", "isa-autosubs", "generate", "apple")
text = ""; t0 = time.time()
gen = None
while time.time() - t0 < 150:
    tr = [t for t in subs(cmd) if "generat" in (t.get("title") or "").lower() or "isa" in (t.get("title") or "").lower() or "apple" in (t.get("title") or "").lower()]
    if tr:
        gen = tr[-1]
        if cmd("get_property", "sid") != gen["id"]: cmd("set_property", "sid", gen["id"])
        text = cmd("get_property", "sub-text") or ""
        if english(text): break
    time.sleep(2)
log = open(LOG, errors="replace").read()[mark:]
check("Generate English subtitles: a track is made", gen is not None, (gen or {}).get("title") or log[-300:])
check("Generate English subtitles: Japanese speech comes out in English", english(text), repr(text[:80]))
shot(cmd, "generated-on")
cmd("script-message", "isa-autosubs", "cancel"); time.sleep(1)

# --- Subtitle style presets
cmd("script-message", "isa-substyle", "show"); time.sleep(1)
s0 = (cmd("get_property", "sub-font-size"), cmd("get_property", "sub-back-color"))
cmd("script-message", "isa-substyle", "preset", "YouTube"); time.sleep(1)
s1 = (cmd("get_property", "sub-font-size"), cmd("get_property", "sub-back-color"))
shot(cmd, "style-preset")
# (the caller restores the user's own style keys afterwards)
check("Subtitle Style: a preset changes the look", s1 != s0, f"{s0} -> {s1}")

# --- Clear saved subtitles (the user's saved files are copied aside first and put back after)
caches = [os.path.expanduser(f"~/Library/Caches/com.isaplayer.app.test/{d}") for d in ("auto-subtitles", "subtitlecat")]
keep = os.path.join(OUT, "saved-subtitles-backup")
subprocess.run(["rm", "-rf", keep]); os.makedirs(keep)
for c in caches:
    if os.path.isdir(c): subprocess.run(["cp", "-Rp", c, keep])
had = sum(len(f) for c in caches for _, _, f in os.walk(c))
cmd("script-message", "isa-autosubs", "clear-saved"); time.sleep(2)
left = sum(len(f) for c in caches for _, _, f in os.walk(c))
for c in caches:
    b = os.path.join(keep, os.path.basename(c))
    if os.path.isdir(b):
        os.makedirs(c, exist_ok=True)
        subprocess.run(["cp", "-Rp", b + "/.", c])
back = sum(len(f) for c in caches for _, _, f in os.walk(c))
check("Clear Saved Subtitles: deletes every saved file", had > 0 and left == 0, f"{had} saved -> {left} after clearing")
check("(test) the user's saved subtitles put back", back == had, f"{back} of {had}")

# --- Embedded subtitles with V
cmd = start(EMB)
st = [t for t in subs(cmd) if not t.get("external")]
cmd("set_property", "pause", False)
cmd("keypress", "v"); time.sleep(1)
sid = cmd("get_property", "sid")
text = ""
for _ in range(40):
    text = cmd("get_property", "sub-text") or ""
    if text.strip(): break
    time.sleep(1)
check("Embedded subtitles: V shows them", sid not in (False, "no", None) and text.strip() != "", f"{len(st)} tracks, sid {sid}, {text[:50]!r}")
shot(cmd, "embedded-on")
subprocess.run(["zsh", f"{ROOT}/isa-build/tools/uitest.sh", "--quit"], capture_output=True)
print(f"\n{sum(results)} passed, {len(results) - sum(results)} failed")
