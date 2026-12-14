#!/usr/bin/env python3
# Isa round 5 end-to-end checks against the stub providers (no real keys, nothing in the real history):
#   fresh chat on every opening, history page (list, search, open, continue, delete, empty),
#   dictation pauses (recordings through the real microphone path), the voice (Gemini stub audio,
#   film ducked and restored, stop), and dropped frames while Isa speaks.
# usage: round5test.py <app> <video with subtitles> <dv video> <voice dir> <shots dir>
import json, os, shutil, socket, subprocess, sys, time

APP, VIDEO, DV, VOICE, SHOTS = sys.argv[1:6]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from testcopy import require_test_copy; require_test_copy(APP)
SOCK = "/tmp/isa-r5.sock"
HIST = "/tmp/isa-r5-history"
results = []

def check(name, ok, detail=""):
    results.append(("PASS " if ok else "FAIL ") + name + ("" if ok else f"  -> {detail}"))
    print(results[-1], flush=True)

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

def launch(video, start, extra=()):
    if os.path.exists(SOCK): os.remove(SOCK)
    args = [os.path.join(APP, "Contents/MacOS", os.path.basename(APP)[:-4])]
    for p in ["anthropic", "openai", "gemini", "tmdb", "vision", "elevenlabs"]:
        args += [f"-isaAssistantBaseURL.{p}", "http://127.0.0.1:8765"]
    args += ["-isaAssistantProvider", "gemini", "-isaAssistantEnabled", "YES", "-isaPreviewLog", "NO",
             "-isaAssistantHistoryDir", HIST, *extra,
             f"--mpv-input-ipc-server={SOCK}", "--mpv-volume=60", "--mpv-mute=no", "--mpv-pause=yes", f"--mpv-start={start}", video]
    return subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def dump(ipc):
    p = "/tmp/isa-r5-dump.json"
    if os.path.exists(p): os.remove(p)
    ipc.isa("dump", p)
    for _ in range(30):
        if os.path.exists(p): break
        time.sleep(0.1)
    return json.load(open(p))

def messages(ipc): return dump(ipc).get("messages", [])

def wait_idle(ipc, t=20):
    end = time.time() + t
    while time.time() < end:
        d = dump(ipc)
        if not d.get("busy") and d.get("messages"): return d
        time.sleep(0.3)
    return dump(ipc)

def hdump(ipc):
    p = "/tmp/isa-r5-hist.txt"
    if os.path.exists(p): os.remove(p)
    ipc.isa("historydump", p)
    for _ in range(30):
        if os.path.exists(p): break
        time.sleep(0.1)
    lines = open(p).read().splitlines()
    out = {"rows": [l[4:] for l in lines if l.startswith("row=")]}
    for l in lines:
        k, _, v = l.partition("=")
        if k != "row": out[k] = v
    return out

def shot(ipc, name):
    p = "/tmp/isa-r5.winid"
    if os.path.exists(p): os.remove(p)
    ipc.cmd("script-message", "isa-ui", "winid", p)
    for _ in range(20):
        if os.path.exists(p) and os.path.getsize(p): break
        time.sleep(0.1)
    time.sleep(0.5)
    subprocess.run(["screencapture", "-x", "-o", "-l", open(p).read().strip(), os.path.join(SHOTS, name)])

def speakstats(ipc):
    p = "/tmp/isa-r5-speak.txt"
    if os.path.exists(p): os.remove(p)
    ipc.isa("speakstats", p)
    for _ in range(30):
        if os.path.exists(p): break
        time.sleep(0.1)
    return dict(kv.split("=", 1) for kv in open(p).read().split() if "=" in kv)

shutil.rmtree(HIST, ignore_errors=True)
os.makedirs(SHOTS, exist_ok=True)
stub = subprocess.Popen([sys.executable, os.path.join(os.path.dirname(__file__), "assistant_stub.py"), "8765"],
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(0.8)
app = None
try:
    # --- 1. Fresh chat on every opening; history keeps the old one ---
    app = launch(VIDEO, 168)
    ipc = IPC(); time.sleep(3)
    ipc.isa("open"); time.sleep(1)
    ipc.isa("ask", "Who", "is", "in", "this", "frame?"); wait_idle(ipc)
    ipc.isa("ask", "What", "is", "happening", "here?"); wait_idle(ipc)
    check("asked two questions", len(messages(ipc)) == 4, len(messages(ipc)))
    ipc.cmd("loadfile", VIDEO)        # the same file again, in the same window
    time.sleep(3)
    ipc.isa("open"); time.sleep(1)
    check("same file opened again: empty chat", messages(ipc) == [], messages(ipc))
    h = hdump(ipc)
    check("the first chat is in the history", h.get("saved") == "1", h)
    ipc.isa("ask", "Pause", "the", "film"); wait_idle(ipc)
    ipc.isa("closewindow"); time.sleep(1.5)
    ipc.cmd("loadfile", VIDEO); time.sleep(3)
    ipc.isa("open"); time.sleep(1)
    check("window closed and video reopened: empty chat", messages(ipc) == [], messages(ipc))
    h = hdump(ipc)
    check("both chats in the history", h.get("saved") == "2", h)

    # --- 2. History page ---
    ipc.isa("history"); time.sleep(0.8)
    h = hdump(ipc)
    check("history list: newest first with title and first question",
          len(h["rows"]) == 2 and h["rows"][0].endswith("| Pause the film") and h["rows"][1].endswith("| Who is in this frame?"), h["rows"])
    check("history list: titled by the episode", all(r.startswith("Suits · S4 E4") for r in h["rows"]), h["rows"])
    shot(ipc, "history-list.png")
    ipc.isa("history", "happening"); time.sleep(0.5)
    h = hdump(ipc)
    check("search finds a chat by a later question", len(h["rows"]) == 1 and "Who is in this frame?" in h["rows"][0], h["rows"])
    shot(ipc, "history-search.png")
    ipc.isa("historyopen", "0"); time.sleep(0.8)
    h = hdump(ipc)
    check("opened chat shows its questions and answers", "Who is in this frame?" in h["detail"] and "What is happening here?" in h["detail"], h["detail"][:200])
    check("same video open: Continue offered", h["canContinue"] .lower() == "true", h)
    check("opened chat is read-only (no Search deeper)", "Search deeper" not in h["detail"], h["detail"][:200])
    shot(ipc, "history-chat.png")
    ipc.isa("continue"); time.sleep(0.8)
    m = messages(ipc)
    check("Continue brings the chat back", len(m) == 4 and m[0]["text"] == "Who is in this frame?", m)
    ipc.isa("ask", "And", "now?"); wait_idle(ipc)
    h = hdump(ipc)
    check("continued chat is saved as the same chat", h.get("saved") == "2", h)
    ipc.isa("history", "nothing", "like", "this"); time.sleep(0.4)
    h = hdump(ipc)
    check("no matches: one quiet line", h["rows"] == [] and "No chats match" in h["empty"], h)
    ipc.isa("history", ""); time.sleep(0.3)
    ipc.isa("historydelete", "0"); time.sleep(0.4)
    h = hdump(ipc)
    check("delete one", h.get("saved") == "1" and len(h["rows"]) == 1, h)
    ipc.isa("historyclear"); time.sleep(0.5)
    ipc.isa("history"); time.sleep(0.4)
    h = hdump(ipc)
    files = [f for f in os.listdir(HIST) if f.endswith(".json")] if os.path.isdir(HIST) else []
    check("clear all: nothing left, empty line shown", h.get("saved") == "0" and files == [] and "No chats yet" in h["empty"], (h, files))
    shot(ipc, "history-empty.png")
    ipc.isa("chat"); time.sleep(0.3)

    # --- 3. Settings: Voice section at two panel sizes ---
    for size, name in [("0", "voice-settings-small.png"), ("2", "voice-settings-large.png")]:
        app.terminate(); app.wait(5)
        app = launch(VIDEO, 168, ["-isaAssistantPanelSize", size])
        ipc = IPC(); time.sleep(3)
        ipc.isa("settings"); time.sleep(1.2)
        ipc.isa("settingsvoice"); time.sleep(0.6)
        shot(ipc, name)
    app.terminate(); app.wait(5); app = None

    # --- 4. Dictation: pauses through the real microphone path (recordings) ---
    def dictate(wav, wait):
        global app
        a = launch(VIDEO, 168, ["-isaAssistantSpeak", "NO"])
        i = IPC(); time.sleep(3)
        open("/tmp/isa-voice.log", "a").write("---- " + os.path.basename(wav) + "\n")
        t0 = time.time()
        i.isa("voicefile", wav)
        end = t0 + wait
        sent_at = None
        while time.time() < end:
            m = messages(i)
            if m and sent_at is None: sent_at = time.time() - t0
            time.sleep(0.25)
        m = messages(i)
        a.terminate(); a.wait(5)
        return [x["text"] for x in m if x["role"] == "user"], sent_at
    q, at = dictate(os.path.join(VOICE, "pauses_1_2.wav"), 20)
    check("1 s and 2 s pauses: one question with all three parts",
          len(q) == 1 and "suit" in q[0].lower() and "angry" in q[0].lower() and "scene" in q[0].lower(), q)
    check("…sent about 3 s after the last word (speech ends at 8.1 s)", at is not None and 10.5 <= at <= 14, at)
    q, at = dictate(os.path.join(VOICE, "pause_35.wav"), 16)
    check("3.5 s pause: sent after the first part only", len(q) == 1 and "pause" in q[0].lower() and "subtitles" not in q[0].lower(), q)
    q, at = dictate(os.path.join(VOICE, "long.wav"), 55)
    check("41 s dictation: not cut, sent once at the end", len(q) == 1 and "storyline" in q[0].lower() and "angry" in q[0].lower() and at and at > 41, (q, at))

    # --- 5. Voice: Gemini stub audio, ducking, stop; frames while speaking (4K Dolby Vision) ---
    app = launch(DV, 20, ["-isaAssistantSpeak", "YES"])
    ipc = IPC(); time.sleep(4)
    ipc.cmd("set_property", "pause", False)
    ipc.cmd("set_property", "fullscreen", True); time.sleep(4)
    ipc.isa("open"); time.sleep(1)
    vol0 = ipc.cmd("get_property", "volume")
    d0 = ipc.cmd("get_property", "frame-drop-count")
    long_text = "Hi, I'm Isa. Ask me anything about what you're watching. " * 3
    ipc.isa("speak", *long_text.split())
    time.sleep(1.2)
    st = speakstats(ipc)
    vol_during = ipc.cmd("get_property", "volume")
    check("voice: Gemini voice used and speaking", st.get("engine") == "gemini" and st.get("speaking") .lower() == "true", st)
    check("voice: first sound quickly", st.get("firstAudioMs", "") != "" and float(st["firstAudioMs"].split(",")[0]) < 1000, st)
    check("voice: film turned down while Isa speaks", abs(vol_during - vol0 * 0.33) < 1, (vol0, vol_during))
    time.sleep(6)
    d1 = ipc.cmd("get_property", "frame-drop-count")
    check("voice: no dropped frames on 4K Dolby Vision while speaking", d1 - d0 == 0, d1 - d0)
    ipc.isa("speakstop"); time.sleep(0.8)
    st = speakstats(ipc)
    check("voice: stop is instant and the film volume comes back", st.get("speaking", "").lower() == "false" and abs(ipc.cmd("get_property", "volume") - vol0) < 0.5, (st, ipc.cmd("get_property", "volume")))
    # A spoken answer: sentences go to the voice as the answer streams.
    ipc.isa("previewvoice", "gemini", "Achernar"); time.sleep(2.5)
    tts = sorted([f for f in os.listdir("/tmp") if f.startswith("isa-stub-") and "tts" in f], key=lambda f: int(f.split("-")[2]))
    body = json.load(open("/tmp/" + tts[-1]))["body"] if tts else {}
    voice = (((body.get("generationConfig") or {}).get("speechConfig") or {}).get("voiceConfig") or {}).get("voice")
    check("voice: preview uses the picked voice", voice == "Achernar", voice)
    texts = [json.load(open("/tmp/" + f))["body"]["contents"][0]["parts"][0]["text"] for f in tts]
    check("voice: only clean words are spoken", all("*" not in t and "http" not in t for t in texts), texts[:3])
    ipc.cmd("set_property", "fullscreen", False); time.sleep(1)
finally:
    if app:
        app.terminate()
        try: app.wait(5)
        except subprocess.TimeoutExpired: app.kill()
    stub.terminate()
    shutil.rmtree(HIST, ignore_errors=True)

fails = sum(r.startswith("FAIL") for r in results)
print(f"{len(results) - fails} passed, {fails} failed")
open("/tmp/isa-round5test.txt", "w").write("\n".join(results) + f"\n{len(results) - fails} passed, {fails} failed\n")
