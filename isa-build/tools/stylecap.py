#!/usr/bin/env python3
"""Capture the player window with each subtitle-style preset (Subtitle Style panel).

  python3 isa-build/tools/stylecap.py <window-id> <seconds> <out-dir> "Netflix" "Prime" ...

Needs a test copy started with --mpv-input-ipc-server=/tmp/isa.sock and a subtitle track on.
Pauses at <seconds>, applies each preset over IPC, waits for the redraw, captures the real window.
"""
import json, os, socket, subprocess, sys, time

def ipc(cmd):
    s = socket.socket(socket.AF_UNIX)
    s.connect("/tmp/isa.sock")
    s.sendall((json.dumps({"command": cmd}) + "\n").encode())
    data = b""
    while not data.endswith(b"\n"):
        data += s.recv(65536)
    s.close()
    return data.decode().strip().splitlines()[-1]

win, at, out = sys.argv[1], float(sys.argv[2]), sys.argv[3]
os.makedirs(out, exist_ok=True)
ipc(["set_property", "pause", True])
for name in sys.argv[4:]:
    ipc(["script-message", "isa-substyle", "preset"] + name.split())
    time.sleep(0.3)
    ipc(["seek", at, "absolute+exact"])
    time.sleep(0.8)
    path = os.path.join(out, name.split()[0].lower() + ".png")
    subprocess.run(["screencapture", "-x", "-o", "-l" + win, path])
    print(name, "->", path)
