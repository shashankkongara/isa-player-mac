# End-to-end check of Isa's tool loop against the stub providers (no keys, no cost).
# Starts assistant_stub.py, opens a test copy of the app on a video for each provider and asks
# questions that make the stub call tools; checks the player really changed and what was sent.
#   python3 isa-build/tools/agenttest.py <app> <video> [start seconds] [expected line ...]
# <app>: the .app to test (a build copy, never the installed one). Writes /tmp/isa-agenttest.txt.
import glob, json, os, socket, subprocess, sys, time

APP, VIDEO = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from testcopy import require_test_copy; require_test_copy(APP)
START = float(sys.argv[3]) if len(sys.argv) > 3 else 168
EXPECT = sys.argv[4:]          # dialogue lines that must be sent for "What did they just say?"
SOCK = "/tmp/isa-agenttest.sock"
HERE = os.path.dirname(os.path.abspath(__file__))
out = []
fails = 0

def check(name, ok, detail=""):
    global fails
    if not ok: fails += 1
    out.append(("PASS " if ok else "FAIL ") + name + ("" if ok else "  -> " + str(detail)[:400]))
    print(out[-1], flush=True)

class IPC:
    def __init__(self):
        for _ in range(100):
            try:
                self.s = socket.socket(socket.AF_UNIX); self.s.connect(SOCK); break
            except OSError: time.sleep(0.2)
        self.f = self.s.makefile("rwb")
    def cmd(self, *a):
        self.f.write((json.dumps({"command": list(a)}) + "\n").encode()); self.f.flush()
        while True:
            r = json.loads(self.f.readline())
            if "event" not in r: return r.get("data")

def stub_bodies():
    files = sorted(glob.glob("/tmp/isa-stub-*.json"), key=lambda p: int(p.split("-")[2]))
    return [json.load(open(p)) for p in files]

def clear_stub():
    for p in glob.glob("/tmp/isa-stub-*.json"): os.remove(p)

def dump(ipc):
    p = "/tmp/isa-agenttest-dump.json"
    if os.path.exists(p): os.remove(p)
    ipc.cmd("script-message", "isa-assistant", "dump", p)
    for _ in range(50):
        if os.path.exists(p):
            try: return json.load(open(p))
            except ValueError: pass
        time.sleep(0.1)
    return {}

TOOL_WORDS = ["tool", "look_at_frame", "get_dialogue", "search_dialogue", "get_playback_state", "play_pause", "set_volume",
              "set_speed", "set_subtitles", "set_audio_track", "set_black_bars", "set_fullscreen", "go_to", "function", "{\""]

def results():
    try: return json.load(open("/tmp/isa-stubresults.json"))
    except (OSError, ValueError): return []

def chat_text():
    try: return open("/tmp/isa-agenttest-dump.json.chat.txt").read()
    except OSError: return ""

def clean_chat(P, q):
    text = chat_text()
    bad = [w for w in TOOL_WORDS if w in text.lower()]
    check(P + q + " -> chat shows no tool names or results", not bad and text.strip() != "", bad or "empty chat")

def ask(ipc, q, chip=None):
    clear_stub()
    if os.path.exists("/tmp/isa-stubresults.json"): os.remove("/tmp/isa-stubresults.json")
    ipc.cmd("set_property", "pause", True)
    ipc.cmd("set_property", "time-pos", START)
    time.sleep(0.6)
    if chip is not None: ipc.cmd("script-message", "isa-assistant", "chip", str(chip))
    else: ipc.cmd("script-message", "isa-assistant", "ask", *q.split(" "))
    t0 = time.time()
    time.sleep(0.5)
    while time.time() - t0 < 40:
        d = dump(ipc)
        if d and not d.get("busy"): break
        time.sleep(0.3)
    d = dump(ipc)
    last = (d.get("messages") or [{}])[-1]
    return last, time.time() - t0

stub = subprocess.Popen([sys.executable, os.path.join(HERE, "assistant_stub.py"), "8765"])
time.sleep(0.8)
try:
    for provider in ["gemini", "anthropic", "openai"]:
        if os.path.exists(SOCK): os.remove(SOCK)
        args = [os.path.join(APP, "Contents/MacOS", os.path.basename(APP)[:-4])]
        for p in ["anthropic", "openai", "gemini", "tmdb", "vision", "elevenlabs"]:
            args += [f"-isaAssistantBaseURL.{p}", "http://127.0.0.1:8765"]
        # Test chats never go into the real history.
        args += ["-isaAssistantHistoryDir", "/tmp/isa-agenttest-history"]
        args += ["-isaAssistantProvider", provider, "-isaAssistantEnabled", "YES", "-isaPreviewLog", "NO",
                 f"--mpv-input-ipc-server={SOCK}", "--mpv-mute=yes", "--mpv-pause=yes", f"--mpv-start={START}", VIDEO]
        app = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            ipc = IPC()
            for _ in range(100):
                if (ipc.cmd("get_property", "duration") or 0) > 0: break
                time.sleep(0.2)
            time.sleep(1.5)
            ipc.cmd("script-message", "isa-assistant", "open")
            time.sleep(0.8)
            P = provider + ": "
            if provider == "gemini":
                ipc.cmd("script-message", "isa-assistant", "selftest", "/tmp/isa-selftest.txt")
                ipc.cmd("script-message", "isa-assistant", "context", "/tmp/isa-agenttest-context.txt")
                time.sleep(3)

            for q in ["can't you see the frame?", "why is she cute?"]:
                m, t = ask(ipc, q)
                r = results()
                check(P + q + " -> looked (image went back to the model)", any(x["image"] for x in r), r)
                check(P + q + " -> reply is Isa's own words", m.get("text") == "Done.", m.get("text"))
                clean_chat(P, q)

            m, t = ask(ipc, "go back 30 seconds")
            pos = ipc.cmd("get_property", "time-pos") or 0
            check(P + "go back 30 seconds -> moved back", abs(pos - (START - 30)) < 2.5, f"pos={pos} {m}")
            clean_chat(P, "go back 30 seconds")

            ipc.cmd("set_property", "sid", "no")
            m, t = ask(ipc, "turn on english subtitles")
            sid = ipc.cmd("get_property", "sid")
            lang = ipc.cmd("get_property", "current-tracks/sub/lang")
            check(P + "english subtitles -> on", sid not in (None, False, "no") and (lang or "").startswith("en"), f"sid={sid} lang={lang} {m}")

            m, t = ask(ipc, "pause, go to 1:00 and turn off subtitles")
            pos = ipc.cmd("get_property", "time-pos") or 0
            sid = ipc.cmd("get_property", "sid")
            paused = ipc.cmd("get_property", "pause")
            check(P + "multi-step (2 rounds): paused, at 1:00, subtitles off", paused is True and abs(pos - 60) < 2.5 and sid in (False, "no"),
                  f"paused={paused} pos={pos} sid={sid} {m.get('actions')}")
            check(P + "multi-step: all three results went back", len(results()) == 3, results())
            clean_chat(P, "multi-step")

            m, t = ask(ipc, None, chip=2)
            bodies = stub_bodies()
            first = json.dumps(bodies[0]["body"]) if bodies else ""
            check(P + "what did they just say -> no web search tool", "google_search" not in first and "web_search" not in first,
                  [b["body"].get("tools") for b in bodies[:1]])
            for line in EXPECT:
                check(P + f"what did they just say -> sent “{line[:40]}”", line in first)
            check(P + "what did they just say -> playhead marked", "playhead" in first)
            clean_chat(P, "what did they just say")
        finally:
            app.terminate()
            try: app.wait(5)
            except subprocess.TimeoutExpired: app.kill()
            time.sleep(1)
finally:
    stub.terminate()
    out.append(f"\n{len(out) - fails} passed, {fails} failed")
    open("/tmp/isa-agenttest.txt", "w").write("\n".join(out) + "\n")
    print(out[-1])
