#!/usr/bin/env python3
"""Dropped frames with the character themes on the playback bar, in a running test copy.

  themeperf.py <mpv socket> [full] [seconds per step] [step ...]     step = theme:layout, e.g. gr:info dd:pill none:info

Each step keeps the bar up and fires a button effect every 0.7 s; a last step switches theme and layout.
Prints drops, late frames and the theme's GPU time. Exit code 1 if a step after the first second dropped a frame.
"""
import json, os, socket, sys, time
sock, args = sys.argv[1], sys.argv[2:]
full = "full" in args
secs = next((float(a) for a in args if a.replace(".", "").isdigit()), 7)
steps = [a for a in args if ":" in a] or ["none:info", "gr:info", "gr:panel", "dd:capsules", "dd:pill"]
KEYS = ["play", "seek", "volS", "fwd", "isa", "subs", "fill", "back", "speed", "audio"]


def cmd(*a):
    with socket.socket(socket.AF_UNIX) as s:
        s.settimeout(8); s.connect(sock)
        s.sendall(json.dumps({"command": list(a), "request_id": 7}).encode() + b"\n")
        buf = b""
        while True:
            buf += s.recv(65536)
            for line in buf.split(b"\n")[:-1]:
                r = json.loads(line)
                if r.get("request_id") == 7: return r.get("data")


def ui(*a): cmd("script-message", "isa-ui", *a)
def drops(): return tuple(cmd("get_property", p) or 0 for p in ("frame-drop-count", "decoder-frame-drop-count", "vo-delayed-frame-count"))


def stats():
    f = f"/tmp/themeperf-{os.getpid()}"
    ui("themestats", f); time.sleep(0.3)
    try: t = open(f).read(); os.remove(f); return t
    except OSError: return "-"


def step(name, t, run):
    a = drops(); at = pos(); end = time.time() + t; i = 0
    while time.time() < end: run(i); i += 1
    if pos() - at < t * 0.8: sys.exit(f"{name}: the film did not keep playing ({pos() - at:.1f} of {t:.0f} s): no result")
    b = drops(); d = [y - x for x, y in zip(a, b)]
    print(f"{name:22} dropped {d[0]} decoder {d[1]} late {d[2]}  {stats()}", flush=True)
    return d[0] + d[1]


def pos(): return cmd("get_property", "time-pos") or 0


# A film on a network drive can take a while to open: nothing counts until it plays.
for _ in range(150):
    p = pos(); time.sleep(0.4)
    if p and pos() > p and cmd("get_property", "video-params"): break
else: sys.exit("the film did not start: no result")
v = cmd("get_property", "video-params") or {}
if full: cmd("set_property", "fullscreen", True)
time.sleep(3)
o = cmd("get_property", "osd-dimensions") or {}
print(f"{cmd('get_property', 'filename')} | {v.get('w')}x{v.get('h')} {v.get('gamma')} {v.get('colormatrix')} {cmd('get_property', 'hwdec-current')} | picture {o.get('w')}x{o.get('h')} | start-up drops {drops()}", flush=True)
bad = 0
ui("theme", "none"); ui("hide"); time.sleep(1)
bad += step("bar hidden", secs, lambda i: time.sleep(0.5))


def fire(i): ui("show"); ui("themefx", KEYS[i % len(KEYS)]); time.sleep(0.7)


for s in steps:
    theme, layout = s.split(":")
    ui("barlayout", layout); ui("theme", theme); ui("show"); time.sleep(1.2)
    bad += step(s, secs, fire)


def switch(i): ui("theme", ("gr", "dd", "im")[i % 3]); ui("barlayout", ("info", "capsules", "panel", "pill")[i % 4]); ui("show"); time.sleep(0.8)


step("switching looks", 4, switch)
ui("barlayout", "info"); ui("theme", "gr")
p = cmd("get_property", "time-pos")
if not p: sys.exit("nothing is playing: no result")
sys.exit(1 if bad else 0)
