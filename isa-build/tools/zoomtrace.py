import json, socket, sys, time
# Trace the black bar zoom: toggles bars in a running test copy (uitest.sh) and prints, every ~15 ms,
# the picture's size on screen. Usage: python3 zoomtrace.py [seconds]
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/isat.sock"); f = s.makefile("rwb")
def cmd(*a):
    f.write((json.dumps({"command": list(a)}) + "\n").encode()); f.flush()
    while True:
        r = json.loads(f.readline())
        if "event" not in r: return r.get("data")
def state():
    d = cmd("get_property", "osd-dimensions")
    return (d["w"], d["h"], d["w"] - d["ml"] - d["mr"], d["h"] - d["mt"] - d["mb"], cmd("get_property", "video-crop"))
print("before", state(), "drops", cmd("get_property", "frame-drop-count"))
cmd("script-message", "isa-ui", "bars")
t0 = time.time(); last = None
while time.time() - t0 < float(sys.argv[1] if len(sys.argv) > 1 else 1.5):
    st = state()
    if st != last: print("%.3f" % (time.time() - t0), st)
    last = st; time.sleep(0.012)
print("after", state(), "drops", cmd("get_property", "frame-drop-count"))
