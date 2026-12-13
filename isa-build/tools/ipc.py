import json, socket, sys, time
# Talk to a running ISA Player started with --mpv-input-ipc-server=/tmp/isa.sock
# Usage: python3 ipc.py '["get_property","video-crop"]' '["set_property","pause",true]'
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv.pop(1) if len(sys.argv)>1 and sys.argv[1].startswith("/tmp/") else "/tmp/isa.sock"); f = s.makefile("rwb")
def cmd(*a):
    f.write((json.dumps({"command": list(a)}) + "\n").encode()); f.flush()
    while True:
        r = json.loads(f.readline())
        if "event" not in r: return r
for line in sys.argv[1:]:
    print(line, "=>", cmd(*json.loads(line)))
