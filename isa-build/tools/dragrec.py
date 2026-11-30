#!/usr/bin/env python3
"""Record the player window while the subtitle size is "dragged" over IPC (Subtitle Style test).

  python3 isa-build/tools/dragrec.py <window-id> <out-dir> [from] [to] [step-ms]

Needs a paused test copy started with --mpv-input-ipc-server=/tmp/isa.sock showing a subtitle.
Records the window with winrec.swift (per-frame report in <out-dir>.txt, changed frames in
<out-dir>) while sending "isa-substyle set size N" from <from> to <to> and back, one step every
<step-ms> (like a slider drag). The window must be visible: a covered window is not redrawn.
"""
import json, signal, socket, subprocess, sys, time

def ipc(*cmd):
    s = socket.socket(socket.AF_UNIX)
    s.connect("/tmp/isa.sock")
    s.sendall((json.dumps({"command": list(cmd)}) + "\n").encode())
    data = b""
    while not data.endswith(b"\n"):
        data += s.recv(65536)
    s.close()

rect, out = sys.argv[1], sys.argv[2]
a = int(sys.argv[3]) if len(sys.argv) > 3 else 30
b = int(sys.argv[4]) if len(sys.argv) > 4 else 60
step = (int(sys.argv[5]) if len(sys.argv) > 5 else 30) / 1000
rec = subprocess.Popen(["swift", "isa-build/tools/winrec.swift", rect, "9", out], stdout=open(out + ".txt", "w"))
time.sleep(4.0)
for n in list(range(a, b + 1)) + list(range(b, a - 1, -1)):
    ipc("script-message", "isa-substyle", "set", "size", str(n))
    time.sleep(step)
time.sleep(1.0)

rec.wait()
print("recorded", out)
