#!/usr/bin/env python3
# Black bars: time from pressing B to the first change of the picture (video-crop / video-zoom), plus
# dropped frames and hwdec. Clear the cache first for a cold run:
#   rm ~/Library/Caches/com.isaplayer.app/blackbars.json
import json, os, socket, subprocess, sys, time
APP, VIDEO, WAIT, FS = sys.argv[1], sys.argv[2], float(sys.argv[3]), sys.argv[4] == "1"
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from testcopy import require_test_copy; require_test_copy(APP)
SOCK = "/tmp/isa-bt.sock"
if os.path.exists(SOCK): os.remove(SOCK)
args = [os.path.join(APP, "Contents/MacOS", os.path.basename(APP)[:-4]), "-isaPreviewLog", "NO", "-isaAutoRemoveBlackBars", "NO",
        f"--mpv-input-ipc-server={SOCK}", "--mpv-mute=yes"] + sys.argv[5:] + [VIDEO]
app = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
for _ in range(150):
    try: s = socket.socket(socket.AF_UNIX); s.connect(SOCK); break
    except OSError: time.sleep(0.2)
f = s.makefile("rwb")
def cmd(*a):
    f.write((json.dumps({"command": list(a)}) + "\n").encode()); f.flush()
    while True:
        r = json.loads(f.readline())
        if "event" not in r: return r.get("data")
try:
    time.sleep(2)
    if FS: cmd("set_property", "fullscreen", True); time.sleep(2)
    d0 = cmd("get_property", "frame-drop-count") or 0
    time.sleep(max(0, WAIT - (4 if FS else 2)))
    z0, c0 = cmd("get_property", "video-zoom"), cmd("get_property", "video-crop")
    t0 = time.time()
    cmd("script-message", "isa-ui", "bars")
    first = None
    while time.time() - t0 < 15:
        z, c = cmd("get_property", "video-zoom"), cmd("get_property", "video-crop")
        if first is None and (abs(z - z0) > 1e-4 or c != c0): first = time.time() - t0
        if first is not None and time.time() - t0 > first + 0.8: break
        time.sleep(0.003)
    time.sleep(1)
    d1 = cmd("get_property", "frame-drop-count") or 0
    print(f"wait {WAIT:.0f}s fs={FS}: first movement {first*1000:.0f} ms" if first is not None else "no movement",
          "| crop", cmd("get_property", "video-crop"), "panscan", cmd("get_property", "panscan"), "osd", cmd("get_property","osd-width"), cmd("get_property","osd-height"), "| dropped during run", d1 - d0, "| hwdec", cmd("get_property", "hwdec-current"))
finally:
    app.terminate()
    try: app.wait(5)
    except subprocess.TimeoutExpired: app.kill()
