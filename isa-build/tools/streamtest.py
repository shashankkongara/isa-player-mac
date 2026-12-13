# Streaming check against a running test copy (uitest.sh): plays for N seconds, then seeks to a few
# spots, and reports stalls, cache, network speed and how long each seek takes to play again.
# Usage: python3 streamtest.py <play seconds> [seek fractions...]
import json, socket, sys, time, urllib.request
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/isat.sock"); f = s.makefile("rwb")
def cmd(*a):
    f.write((json.dumps({"command": list(a)}) + "\n").encode()); f.flush()
    while True:
        r = json.loads(f.readline())
        if "event" not in r: return r.get("data")
def eng():
    try: return json.load(urllib.request.urlopen("http://127.0.0.1:5574/status", timeout=1))
    except Exception: return {}
def g(p):
    v = cmd("get_property", p); return v
MODE = __import__("os").environ.get("SEEKMODE", "absolute")
play = float(sys.argv[1]); seeks = [float(x) for x in sys.argv[2:]]
t0 = time.time(); stalls = 0; stalled_time = 0.0; was = False; mb0 = eng().get("downloaded_mb", 0)
mins = 1e9
while time.time() - t0 < play:
    pc = g("paused-for-cache"); cd = g("demuxer-cache-duration") or 0
    if pc and not was: stalls += 1
    if pc: stalled_time += 0.5
    was = pc; mins = min(mins, cd) if time.time() - t0 > 8 else mins
    time.sleep(0.5)
mb1 = eng().get("downloaded_mb", 0)
print("play %.0fs: stalls %d (%.1fs), lowest cache ahead %.1fs (after 8s), drops %s/%s, network %.1f MB/s, cache now %.0fs %.0fMB" % (
    play, stalls, stalled_time, mins, g("frame-drop-count"), g("decoder-frame-drop-count"),
    (mb1 - mb0) / play, g("demuxer-cache-duration") or 0, (g("demuxer-cache-state") or {}).get("fw-bytes", 0) / 1e6))
dur = g("duration")
for fr in seeks:
    target = dur * fr
    t = time.time(); cmd("seek", target, MODE)
    time.sleep(0.15)
    while True:
        pos = g("time-pos") or 0
        if not g("paused-for-cache") and not g("seeking") and abs(pos - target) < 30 and (g("demuxer-cache-duration") or 0) > 1:
            p1 = pos; time.sleep(0.4)
            if (g("time-pos") or 0) > p1: break
        if time.time() - t > 30: print("seek to %.0f%%: no playback after 30 s" % (fr * 100)); break
        time.sleep(0.05)
    else: pass
    print("seek to %.0f%%: playing again after %.2f s" % (fr * 100, time.time() - t - 0.4))
    time.sleep(3)
