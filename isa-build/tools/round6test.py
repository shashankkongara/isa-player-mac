#!/usr/bin/env python3
# Isa round 6 checks against the stub providers (no real keys, a scratch history folder):
#   header buttons on every page (none shown dead; New chat works from History and Settings),
#   the chat never jumps while an answer streams (real scroll-wheel events, 16+ messages),
#   follow-ups at the same moment reuse the earlier picture (history sent, no second thumbnail).
# usage: round6test.py <app> <video>
import glob, json, os, shutil, socket, subprocess, sys, time

APP, VIDEO = sys.argv[1:3]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from testcopy import require_test_copy; require_test_copy(APP)
SOCK = "/tmp/isa-r6.sock"
HIST = "/tmp/isa-r6-history"
results = []

def check(name, ok, detail=""):
    results.append(("PASS " if ok else "FAIL ") + name + ("" if ok else f"  -> {detail}"))
    print(results[-1], flush=True)

def launch():
    if os.path.exists(SOCK): os.remove(SOCK)
    args = [os.path.join(APP, "Contents/MacOS", os.path.basename(APP)[:-4])]
    for p in ["anthropic", "openai", "gemini", "tmdb", "vision", "elevenlabs"]:
        args += [f"-isaAssistantBaseURL.{p}", "http://127.0.0.1:8765"]
    args += ["-isaAssistantProvider", "gemini", "-isaAssistantEnabled", "YES", "-isaPreviewLog", "NO",
             "-isaAssistantHistoryDir", HIST, "-isaAssistantSpeak", "NO", "-isaAssistantPanelSize", "0",
             f"--mpv-input-ipc-server={SOCK}", "--mpv-mute=yes", "--mpv-pause=yes", "--mpv-start=120", VIDEO]
    return subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

class IPC:
    def __init__(self):
        for _ in range(150):
            try:
                self.s = socket.socket(socket.AF_UNIX); self.s.connect(SOCK); break
            except OSError: time.sleep(0.2)
        self.f = self.s.makefile("rwb")
    def cmd(self, *a):
        self.f.write((json.dumps({"command": list(a)}) + "\n").encode()); self.f.flush()
        while True:
            r = json.loads(self.f.readline())
            if "event" not in r: return r.get("data")
    def isa(self, *a): return self.cmd("script-message", "isa-assistant", *a)
    def read(self, hook, *extra):
        p = f"/tmp/isa-r6-{hook}.txt"
        if os.path.exists(p): os.remove(p)
        self.isa(hook, p, *extra)
        for _ in range(40):
            if os.path.exists(p) and os.path.getsize(p): break
            time.sleep(0.05)
        return open(p).read().strip()

def dump(ipc):
    return json.loads(ipc.read("dump"))

def wait_idle(ipc, t=30):
    end = time.time() + t
    while time.time() < end:
        d = dump(ipc)
        if not d.get("busy"): return d
        time.sleep(0.2)
    return dump(ipc)

def header(ipc): return dict(kv.split("=") for kv in ipc.read("header").split())
def scroll(ipc):
    off, mx, fol = ipc.read("scrollstate").split()
    return float(off), float(mx), fol == "true"

shutil.rmtree(HIST, ignore_errors=True)
for f in glob.glob("/tmp/isa-stub-*.json"): os.remove(f)
stub = subprocess.Popen([sys.executable, os.path.join(os.path.dirname(__file__), "assistant_stub.py"), "8765"],
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(0.8)
app = launch()
try:
    ipc = IPC(); time.sleep(3)
    ipc.cmd("set_property", "pause", True)
    ipc.isa("open"); time.sleep(1)

    # --- 1. Header buttons ---
    h = header(ipc)
    check("empty chat: nothing dead, no trash, New chat on", "DEAD" not in h.values() and h["trash"] == "hidden" and h["new"] == "on", h)
    ipc.isa("ask", "Who", "is", "he?"); wait_idle(ipc)
    h = header(ipc)
    check("chat: trash and New chat on, small orb shown", h["trash"] == "on" and h["new"] == "on" and h["orb"] == "shown", h)
    ipc.isa("click", "history"); time.sleep(0.6)
    h = header(ipc)
    check("History: New chat on, no dead trash, small orb shown", h["page"] == "history" and h["new"] == "on"
          and h["trash"] == "hidden" and h["orb"] == "shown" and "DEAD" not in h.values(), h)
    ipc.isa("click", "new"); time.sleep(0.6)
    h = header(ipc); d = dump(ipc)
    check("New chat from History: empty chat page", h["page"] == "chat" and d["messages"] == [], (h, len(d["messages"])))
    ipc.isa("ask", "Who", "is", "he?"); wait_idle(ipc)
    ipc.isa("click", "gear"); time.sleep(0.6)
    h = header(ipc)
    check("Settings: New chat on, trash hidden, small orb shown", h["page"] == "settings" and h["new"] == "on"
          and h["trash"] == "hidden" and h["orb"] == "shown", h)
    ipc.isa("click", "new"); time.sleep(0.6)
    h = header(ipc); d = dump(ipc)
    check("New chat from Settings: empty chat page", h["page"] == "chat" and d["messages"] == [], (h, len(d["messages"])))

    # --- 2. Scrolling in a long chat ---
    for i in range(8):
        ipc.isa("ask", "Question", str(i + 1), "about", "this", "scene?"); wait_idle(ipc)
    d = dump(ipc)
    off, mx, fol = scroll(ipc)
    check("16 messages, chat at the newest", len(d["messages"]) == 16 and mx > 50 and abs(off - mx) < 2 and fol, (len(d["messages"]), off, mx, fol))
    # A follow-up: the view follows the streaming answer and never moves up.
    ipc.isa("ask", "Answer", "slowly", "please")
    samples = []
    t0 = time.time()
    while time.time() - t0 < 2.5:
        samples.append(scroll(ipc)); time.sleep(0.1)
    check("while streaming: stays at the newest, never jumps away", all(abs(o - m) < 2 for o, m, _ in samples) and samples[-1][1] > samples[0][1],
          [(round(o), round(m)) for o, m, _ in samples])
    # He scrolls up to read: the view stays exactly where he put it while the answer grows.
    ipc.isa("wheel", "400"); time.sleep(0.3)
    o1, m1, f1 = scroll(ipc)
    held = []
    for _ in range(12):
        time.sleep(0.15); held.append(scroll(ipc))
    grew = held[-1][1] > m1
    check("scrolled up during streaming: stays put, stops following", not f1 and all(abs(o - o1) < 0.5 for o, _, _ in held) and grew,
          (o1, m1, f1, [(round(o), round(m)) for o, m, _ in held]))
    wait_idle(ipc)
    o2, _, _ = scroll(ipc)
    check("answer finished: still where he was reading", abs(o2 - o1) < 0.5, (o1, o2))
    ipc.isa("wheel", "-100000"); time.sleep(0.3)
    o3, m3, f3 = scroll(ipc)
    check("back at the bottom: following again", f3 and abs(o3 - m3) < 2, (o3, m3, f3))
    ipc.isa("wheel", "300"); time.sleep(0.2)
    ipc.isa("ask", "One", "more?"); time.sleep(0.2)
    o4, m4, f4 = scroll(ipc)
    check("a new question jumps to the newest", f4 and abs(o4 - m4) < 8, (o4, m4, f4))
    wait_idle(ipc)

    # --- 3. Follow-up at the same moment reuses the picture ---
    ipc.isa("click", "new"); time.sleep(0.5)
    for f in glob.glob("/tmp/isa-stub-*.json"): os.remove(f)
    ipc.isa("askframe", "Who", "is", "in", "this", "frame?"); wait_idle(ipc)
    ipc.isa("askframe", "what", "doe", "si", "tmena"); wait_idle(ipc)
    d = dump(ipc)
    users = [m for m in d["messages"] if m["role"] == "user"]
    check("first question shows the frame", "thumbnail" in users[0], users[0])
    check("follow-up at the same moment: no second thumbnail", "thumbnail" not in users[1], users[1])
    reqs = sorted(glob.glob("/tmp/isa-stub-*streamGenerateContent.json"), key=lambda f: int(f.split("-")[2]))
    body = json.load(open(reqs[-1]))["body"]
    contents = body["contents"]
    first_user = contents[0]
    has_img = any("inline_data" in p for p in first_user["parts"])
    texts = " ".join(p.get("text", "") for c in contents for p in c["parts"])
    check("follow-up request carries the earlier question, answer and picture",
          len(contents) >= 3 and has_img and "Who is in this frame?" in texts and contents[1]["role"] == "model", [c["role"] for c in contents])
    last_parts = contents[-1]["parts"]
    check("…and no new picture with the follow-up", not any("inline_data" in p for p in last_parts))
    check("…and says the earlier picture is still on screen", "is still what is on screen" in last_parts[-1]["text"])
    # The playhead moves: a new frame and thumbnail again.
    ipc.cmd("seek", 30, "relative"); time.sleep(1)
    ipc.isa("askframe", "And", "now?"); wait_idle(ipc)
    d = dump(ipc)
    users = [m for m in d["messages"] if m["role"] == "user"]
    check("after the playhead moved: a new frame is shown", "thumbnail" in users[2], users[2])
    body = json.load(open(sorted(glob.glob("/tmp/isa-stub-*streamGenerateContent.json"), key=lambda f: int(f.split("-")[2]))[-1]))["body"]
    imgs = sum(1 for c in body["contents"] for p in c["parts"] if "inline_data" in p)
    check("…and only one picture travels (old ones dropped)", imgs == 1, imgs)
finally:
    app.terminate()
    try: app.wait(5)
    except subprocess.TimeoutExpired: app.kill()
    stub.terminate()
    shutil.rmtree(HIST, ignore_errors=True)

fails = sum(r.startswith("FAIL") for r in results)
print(f"{len(results) - fails} passed, {fails} failed")
open("/tmp/isa-round6test.txt", "w").write("\n".join(results) + f"\n{len(results) - fails} passed, {fails} failed\n")
