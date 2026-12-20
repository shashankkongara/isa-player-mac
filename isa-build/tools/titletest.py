#!/usr/bin/env python3
# Titles follow the file: opens A, then B in the same window (loadfile, playlist-next, Finder's Open With
# path, full screen, Isa open) and checks the window title, control bar title and Isa's title are B's,
# and that Open With leaves one player window. usage: titletest.py <app> <file A> <file B>
import json, os, socket, subprocess, sys, time
APP=sys.argv[1]; A=sys.argv[2]; B=sys.argv[3]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from testcopy import require_test_copy; require_test_copy(APP)
SOCK="/tmp/isa-t.sock"
if os.path.exists(SOCK): os.remove(SOCK)
args=[os.path.join(APP,"Contents/MacOS",os.path.basename(APP)[:-4]),"-isaAssistantHistoryDir","/tmp/isa-t-hist","-isaPreviewLog","NO",
      f"--mpv-input-ipc-server={SOCK}","--mpv-mute=yes",A]
app=subprocess.Popen(args,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
for _ in range(150):
    try: s=socket.socket(socket.AF_UNIX); s.connect(SOCK); break
    except OSError: time.sleep(0.2)
f=s.makefile("rwb")
def cmd(*a):
    f.write((json.dumps({"command":list(a)})+"\n").encode()); f.flush()
    while True:
        r=json.loads(f.readline())
        if "event" not in r: return r.get("data")
bad=0
def titles(tag, want):
    global bad
    p="/tmp/isa-t-titles.txt"
    if os.path.exists(p): os.remove(p)
    cmd("script-message","isa-assistant","titles",p); time.sleep(0.3)
    d=dict(l.split("=",1) for l in open(p).read().splitlines() if "=" in l)
    w=os.path.splitext(os.path.basename(want))[0]
    import re
    ep=re.search(r"S0?(\d+)E0?(\d+)",w); isa_ok = d["isa"]=="" or (ep and f"S{ep.group(1)} E{ep.group(2)}" in d["isa"])
    # The bar shows the film's or episode's clean name, with "Season x · Episode y" above it.
    norm=lambda t: re.sub(r"[\W_]+"," ",t).strip().lower()
    bar_ok = norm(d["bar"])!="" and norm(d["bar"]) in norm(w) and (not ep or f"Season {ep.group(1)} · Episode {ep.group(2)}" in d["barline"])
    ok = w in d["window"] and bar_ok and bool(isa_ok) and d["file"]==os.path.basename(want)
    bad += not ok
    print(("PASS " if ok else "FAIL ")+tag, {k:v[:40] for k,v in d.items()})
try:
    time.sleep(3)
    cmd("script-message","isa-ui","showbar") 
    titles("A at start", A)
    cmd("loadfile",B,"replace"); time.sleep(3); titles("B loaded (bar not re-shown)", B)
    cmd("loadfile",A,"append"); cmd("playlist-next"); time.sleep(3); titles("A via playlist-next", A)
    cmd("script-message","isa-assistant","openwith",B); time.sleep(4); titles("B via Open With", B)
    WT="/tmp/isa-windowtitles"
    if not os.path.exists(WT):
        subprocess.run(["swiftc","-O","-o",WT,os.path.join(os.path.dirname(os.path.abspath(__file__)),"windowtitles.swift")])
    stems=[os.path.splitext(os.path.basename(x))[0][:30] for x in (A,B)]
    wins=[l for l in subprocess.run([WT,str(app.pid)],capture_output=True,text=True).stdout.splitlines() if any(st in l for st in stems)]
    print(("PASS " if len(wins)==1 else "FAIL ")+"one player window", len(wins)); bad += len(wins)!=1
    cmd("set_property","fullscreen",True); time.sleep(2)
    cmd("script-message","isa-assistant","openwith",A); time.sleep(4); titles("A via Open With, full screen", A)
    cmd("script-message","isa-assistant","open"); time.sleep(1)
    cmd("script-message","isa-assistant","openwith",B); time.sleep(4); titles("B via Open With, full screen, Isa open", B)
    cmd("set_property","fullscreen",False); time.sleep(2)
finally:
    app.terminate()
print("failures", bad)
