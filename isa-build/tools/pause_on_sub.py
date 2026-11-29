import json, socket, sys, time
# Wait (up to N seconds, default 30) until a subtitle line is showing, then pause on it.
# Works with an ISA Player started with --mpv-input-ipc-server=/tmp/isa.sock
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/isa.sock"); f = s.makefile("rwb")
def cmd(*a):
    f.write((json.dumps({"command": list(a)}) + "\n").encode()); f.flush()
    while True:
        r = json.loads(f.readline())
        if "event" not in r: return r.get("data")
limit = float(sys.argv[1]) if len(sys.argv) > 1 else 30
cmd("set_property", "pause", False)
end = time.time() + limit
while time.time() < end:
    text = cmd("get_property", "sub-text")
    if text:
        time.sleep(0.3)
        cmd("set_property", "pause", True)
        print("paused at", cmd("get_property", "time-pos"), repr(cmd("get_property", "sub-text")))
        sys.exit(0)
    time.sleep(0.25)
print("no subtitle within", limit, "s"); sys.exit(1)
