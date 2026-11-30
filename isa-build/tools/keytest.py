#!/usr/bin/env python3
"""Press a key in a paused test copy and capture the real window after each press.

  python3 isa-build/tools/keytest.py <window-id> <seconds> <key> <presses> <out-dir> [--hide-subs]

Plays briefly to <seconds> and pauses (so the paused frame is the real one), optionally turns
subtitles off and hidden (worst case for V), then presses <key> and captures after each press.
"""
import json, os, socket, subprocess, sys, time

def ipc(*cmd):
    s = socket.socket(socket.AF_UNIX)
    s.connect("/tmp/isa.sock")
    s.sendall((json.dumps({"command": list(cmd)}) + "\n").encode())
    data = b""
    while not data.endswith(b"\n"):
        data += s.recv(65536)
    s.close()
    return json.loads(data.decode().strip().splitlines()[-1])

win, at, key, presses, out = sys.argv[1], float(sys.argv[2]), sys.argv[3], int(sys.argv[4]), sys.argv[5]
os.makedirs(out, exist_ok=True)
ipc("seek", at - 1.0, "absolute+exact")
ipc("set_property", "pause", False)
time.sleep(1.0)
ipc("set_property", "pause", True)
time.sleep(0.5)
if "--hide-subs" in sys.argv:
    ipc("set_property", "sid", "no")
    ipc("set_property", "sub-visibility", False)
    time.sleep(0.3)
for i in range(1, presses + 1):
    ipc("keypress", key)
    time.sleep(1.2)
    sid = ipc("get_property", "sid").get("data")
    vis = ipc("get_property", "sub-visibility").get("data")
    path = os.path.join(out, f"{key}{i}.png")
    subprocess.run(["screencapture", "-x", "-o", "-l" + win, path])
    print(f"press {i}: sid={sid} visible={vis} -> {path}")
