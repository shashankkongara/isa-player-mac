#!/usr/bin/env python3
"""Dropped frames with the playback bar on screen, per layout, in a test copy (uitest.sh already running).

  zsh isa-build/tools/uitest.sh <video>; python3 isa-build/tools/barperf.py [full] [seconds] [layout ...]

Per layout: the bar shown all the time (its moving light on), then the bar coming and going every second
with subtitles on, so they glide above it and back. `full`: real full screen on the screen the window is on.
"""
import json, socket, sys, time
SOCK = "/tmp/isat.sock"
args = sys.argv[1:]
full = "full" in args
secs = next((float(a) for a in args if a.replace(".", "").isdigit()), 10)
layouts = [a for a in args if a in ("pill", "info", "panel", "capsules")] or ["pill", "info", "panel", "capsules"]


def cmd(*a):
    with socket.socket(socket.AF_UNIX) as s:
        s.settimeout(5); s.connect(SOCK)
        s.sendall(json.dumps({"command": list(a), "request_id": 7}).encode() + b"\n")
        buf = b""
        while True:
            buf += s.recv(65536)
            for line in buf.split(b"\n")[:-1]:
                r = json.loads(line)
                if r.get("request_id") == 7: return r.get("data")


def ui(*a): cmd("script-message", "isa-ui", *a)


def drops(): return (cmd("get_property", "frame-drop-count") or 0) + (cmd("get_property", "decoder-frame-drop-count") or 0)


ui("hide")
cmd("set_property", "pause", False)
if full: cmd("set_property", "fullscreen", True)
time.sleep(5)
base = drops(); time.sleep(secs); print(f"{'bar hidden':24} {drops() - base} dropped in {secs:.0f} s", flush=True)
failed = 0
film = cmd("get_property", "path")
if not cmd("get_property", "time-pos") or not cmd("get_property", "width"):
    sys.exit(f"nothing is playing ({film}): no result")
has_subs = any(t["type"] == "sub" for t in cmd("get_property", "track-list") or [])
for layout in layouts:
    ui("barlayout", layout); ui("barreset"); ui("barset", "movingLight", "true"); ui("show"); time.sleep(1.5)
    base, end = drops(), time.time() + secs
    while time.time() < end: ui("show"); time.sleep(0.8)
    shown = drops() - base
    if has_subs: cmd("set_property", "sid", 1)
    time.sleep(1); base, end = drops(), time.time() + secs
    while time.time() < end: ui("hide"); time.sleep(1); ui("show"); time.sleep(1)
    moving = drops() - base
    cmd("set_property", "sid", "no")
    ui("barreset")
    print(f"{layout:24} bar shown {shown}, bar coming and going {moving} dropped", flush=True)
    failed += shown + moving
if cmd("get_property", "path") != film or not cmd("get_property", "time-pos"):
    sys.exit("the film stopped or changed during the test: no result")
ui("barlayout", "pill")
if full: cmd("set_property", "fullscreen", False)
sys.exit(1 if failed else 0)
