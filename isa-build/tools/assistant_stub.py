# A stand-in for the AI providers, for testing the assistant without API keys or cost.
# Answers like Anthropic (/v1/messages), OpenAI (/v1/responses), Gemini (:streamGenerateContent),
# their model lists, Google Cloud Vision (/v1/images:annotate) and TMDB (/3/...), streaming in each
# provider's event format. Key "bad" gets each provider's 401 error.
#   python3 isa-build/tools/assistant_stub.py [port]          (default 8765)
# Point the Beta at it (and back with `defaults delete com.isaplayer.beta isaAssistantBaseURL.<p>`):
#   defaults write com.isaplayer.beta isaAssistantBaseURL.anthropic http://127.0.0.1:8765
# Each request body is saved (images shortened) to /tmp/isa-stub-<n>-<path>.json.
import json, re, time, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
ANSWER = ["This is ", "**Prabhas** as Raja Saab ", "(high confidence): the cast list names him, ",
          "and the image search matches a still of this scene.\n\n- Setting: a roadside eatery at night\n",
          "- Nothing here spoils what comes later."]
count = 0

# Scripted tool use: questions containing a trigger make the stub call Isa's tools, one round per
# step, then answer with what the tools returned (so a test can check the loop end to end).
SCRIPTS = [
    ("can't you see", [[("look_at_frame", {})]]),
    ("why is she cute", [[("look_at_frame", {})]]),
    ("go back 30", [[("seek", {"by": -30})]]),
    ("english subtitles", [[("set_subtitles", {"track": "English"})]]),
    ("pause, go to 1:00 and turn off subtitles", [[("play_pause", {"playing": False})],
                                                  [("seek", {"to": "1:00"}), ("set_subtitles", {"track": "off"})]]),
    ("what did they just say", [[("get_dialogue", {})]]),
]

def script_for(question):
    q = (question or "").lower()
    for trigger, rounds in SCRIPTS:
        if trigger in q: return rounds
    return None

def question_of(text):
    return text.split("[Question]")[-1].strip() if "[Question]" in text else text

def tool_answer(results):
    # results: list of (text, has_image). What came back is written to a file for the test to check;
    # the answer itself is short and natural, like Isa's (the chat never shows tool results).
    with open("/tmp/isa-stubresults.json", "w") as f:
        json.dump([{"text": t, "image": img} for t, img in results], f)
    return "Done."

def anthropic_state(body):
    msgs = body.get("messages", [])
    question, rounds, results = "", 0, []
    for m in msgs:
        c = m.get("content")
        if m["role"] == "assistant":
            if isinstance(c, list) and any(b.get("type") == "tool_use" for b in c): rounds += 1
            continue
        if isinstance(c, list):
            for b in c:
                if b.get("type") == "text" and "[Question]" in b.get("text", ""): question = question_of(b["text"]); results = []
                if b.get("type") == "tool_result":
                    cs = b.get("content", [])
                    txt = " ".join(x.get("text", "") for x in cs if x.get("type") == "text")
                    results.append((txt, any(x.get("type") == "image" for x in cs)))
        elif isinstance(c, str) and "[Question]" in c: question = question_of(c)
    return question, rounds, results

def openai_state(body):
    question, rounds, results = "", 0, []
    calls_seen = set()
    for it in body.get("input", []):
        if it.get("role") == "user":
            for c in it.get("content", []):
                if c.get("type") == "input_text" and "[Question]" in c.get("text", ""): question = question_of(c["text"]); results = []
        if it.get("type") == "function_call": calls_seen.add(it.get("call_id"))
        if it.get("type") == "function_call_output":
            o = it.get("output")
            if isinstance(o, list):
                results.append((" ".join(x.get("text", "") for x in o if x.get("type") == "input_text"), any(x.get("type") == "input_image" for x in o)))
            else:
                results.append((o or "", False))
    rounds = len([i for i in body.get("input", []) if i.get("type") == "function_call" and i.get("call_id", "").startswith("call_r")])
    rounds = len({c.split("_")[1] for c in calls_seen if c and c.startswith("call_r")})
    return question, rounds, results

def gemini_state(body):
    question, rounds, results = "", 0, []
    for c in body.get("contents", []):
        parts = c.get("parts", [])
        if c.get("role") == "model":
            if any("functionCall" in p for p in parts): rounds += 1
            continue
        for p in parts:
            if "[Question]" in p.get("text", ""): question = question_of(p["text"]); results = []
            fr = p.get("functionResponse")
            if fr:
                r = fr.get("response", {})
                results.append((r.get("result") or r.get("error") or "", bool(fr.get("parts"))))
    return question, rounds, results

def shorten(o):
    if isinstance(o, dict): return {k: shorten(v) for k, v in o.items()}
    if isinstance(o, list): return [shorten(v) for v in o]
    # Only shorten base64 data (images); text is kept whole so tests can check what was sent.
    if isinstance(o, str) and len(o) > 300 and " " not in o[:300]: return o[:60] + f"...<{len(o)} chars>"
    return o

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass

    def key(self):
        return (self.headers.get("x-api-key") or self.headers.get("x-goog-api-key")
                or (self.headers.get("Authorization") or "").replace("Bearer ", "")
                or ("bad" if "api_key=bad" in self.path else "ok"))

    def json(self, code, obj):
        data = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers(); self.wfile.write(data)

    def sse_start(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Connection", "close")
        self.end_headers()

    def send(self, obj, event=None):
        line = (f"event: {event}\n" if event else "") + "data: " + json.dumps(obj) + "\n\n"
        self.wfile.write(line.encode()); self.wfile.flush()

    def do_GET(self):
        bad = self.key() == "bad"
        if self.path.startswith("/v1/models"):
            if bad: return self.json(401, {"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}})
            if self.headers.get("x-api-key"):
                return self.json(200, {"data": [{"id": i, "type": "model"} for i in ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5", "claude-fable-5-2"]], "has_more": False})
            return self.json(200, {"object": "list", "data": [{"id": i, "object": "model"} for i in ["gpt-6.2-sol", "gpt-6.3-astra", "gpt-image-2", "text-embedding-4", "gpt-6-luna"]]})
        if self.path.startswith("/v1beta/models"):
            if bad: return self.json(400, {"error": {"code": 400, "message": "API key not valid. Please pass a valid API key.", "status": "INVALID_ARGUMENT"}})
            return self.json(200, {"models": [
                {"name": "models/gemini-4-hydrogen", "supportedGenerationMethods": ["generateContent", "countTokens"]},
                {"name": "models/gemini-4-carbon", "supportedGenerationMethods": ["generateContent"]},
                {"name": "models/text-embedding-005", "supportedGenerationMethods": ["embedContent"]}]})
        if self.path.startswith("/3/search/movie"):
            return self.json(200, {"results": [{"id": 1, "title": "The Raja Saab", "release_date": "2026-01-09"}]})
        if self.path.startswith("/3/movie/1"):
            return self.json(200, {"id": 1, "title": "The Raja Saab", "release_date": "2026-01-09", "runtime": 180,
                                   "overview": "A young man inherits a haunted palace.",
                                   "credits": {"cast": [{"name": "Prabhas", "character": "Raja Saab"},
                                                        {"name": "Sanjay Dutt", "character": "Grandfather"}]}})
        self.json(404, {"error": {"message": "not found"}})

    def do_POST(self):
        global count
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        count += 1
        name = self.path.split("?")[0].strip("/").replace("/", "_").replace(":", "_")
        with open(f"/tmp/isa-stub-{count}-{name}.json", "w") as f:
            json.dump({"path": self.path.split("?")[0], "body": shorten(body)}, f, indent=1)
        bad = self.key() == "bad"
        # Canned text that is plainly a test and names the question (never mistaken for Isa's real answer).
        m = re.findall(r"\[Question\](?:\\n|\s)*(.*?)(?:\\n|\")", json.dumps(body))
        q = (m[-1] if m else "").strip()[:80]
        self.answer = [f"[Test server, not a real answer] You asked: \u201c{q}\u201d. Canned text: "] + ANSWER
        delay = 0.12
        if "slowly" in q.lower():   # tests that need to act while an answer streams
            delay = 0.5
            self.answer = self.answer + ["\n\nMore canned lines so the answer is long:\n"] + [f"- Line {i} of the slow test answer.\n" for i in range(1, 13)]
        if self.path.startswith("/v1/messages"):
            if bad: return self.json(401, {"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}})
            self.sse_start()
            self.send({"type": "message_start", "message": {"id": "msg_1", "type": "message", "role": "assistant", "content": [], "model": body.get("model")}}, "message_start")
            q, rounds, results = anthropic_state(body)
            script = script_for(q)
            if script is not None and body.get("tools"):
                if rounds < len(script) and body.get("tool_choice", {}).get("type") != "none":
                    for i, (name, args) in enumerate(script[rounds]):
                        self.send({"type": "content_block_start", "index": i, "content_block": {"type": "tool_use", "id": f"toolu_{rounds}_{i}", "name": name, "input": {}}}, "content_block_start")
                        js = json.dumps(args)
                        for k in range(0, len(js), 7):
                            self.send({"type": "content_block_delta", "index": i, "delta": {"type": "input_json_delta", "partial_json": js[k:k+7]}}, "content_block_delta")
                        self.send({"type": "content_block_stop", "index": i}, "content_block_stop")
                    self.send({"type": "message_delta", "delta": {"stop_reason": "tool_use", "stop_sequence": None}, "usage": {"output_tokens": 20}}, "message_delta")
                    self.send({"type": "message_stop"}, "message_stop")
                    return
                self.send({"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}, "content_block_start")
                self.send({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": tool_answer(results)}}, "content_block_delta")
                self.send({"type": "content_block_stop", "index": 0}, "content_block_stop")
                self.send({"type": "message_delta", "delta": {"stop_reason": "end_turn", "stop_sequence": None}, "usage": {"output_tokens": 20}}, "message_delta")
                self.send({"type": "message_stop"}, "message_stop")
                return
            self.send({"type": "content_block_start", "index": 0, "content_block": {"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search", "input": {}}}, "content_block_start")
            self.send({"type": "content_block_delta", "index": 0, "delta": {"type": "input_json_delta", "partial_json": "{\"query\":\"The Raja Saab cast\"}"}}, "content_block_delta")
            self.send({"type": "content_block_stop", "index": 0}, "content_block_stop"); time.sleep(0.6)
            self.send({"type": "content_block_start", "index": 1, "content_block": {"type": "web_search_tool_result", "tool_use_id": "srvtoolu_1", "content": [
                {"type": "web_search_result", "url": "https://en.wikipedia.org/wiki/The_Raja_Saab", "title": "The Raja Saab - Wikipedia", "encrypted_content": "x"}]}}, "content_block_start")
            self.send({"type": "content_block_stop", "index": 1}, "content_block_stop")
            self.send({"type": "content_block_start", "index": 2, "content_block": {"type": "text", "text": ""}}, "content_block_start")
            for i, t in enumerate(self.answer):
                time.sleep(delay)
                self.send({"type": "content_block_delta", "index": 2, "delta": {"type": "text_delta", "text": t}}, "content_block_delta")
                if i == 1:
                    self.send({"type": "content_block_delta", "index": 2, "delta": {"type": "citations_delta", "citation": {"type": "web_search_result_location", "url": "https://en.wikipedia.org/wiki/The_Raja_Saab", "title": "The Raja Saab - Wikipedia", "cited_text": "Prabhas", "encrypted_index": "y"}}}, "content_block_delta")
            self.send({"type": "content_block_stop", "index": 2}, "content_block_stop")
            self.send({"type": "message_delta", "delta": {"stop_reason": "end_turn", "stop_sequence": None}, "usage": {"output_tokens": 40}}, "message_delta")
            self.send({"type": "message_stop"}, "message_stop")
            return
        if self.path.startswith("/v1/responses"):
            if bad: return self.json(401, {"error": {"message": "Incorrect API key provided: bad.", "type": "invalid_request_error", "code": "invalid_api_key"}})
            self.sse_start(); n = 0
            def ev(o):
                nonlocal n; o["sequence_number"] = n; n += 1; self.send(o, o["type"])
            ev({"type": "response.created", "response": {"id": "resp_1", "status": "in_progress"}})
            q, rounds, results = openai_state(body)
            script = script_for(q)
            if script is not None and body.get("tools"):
                if rounds < len(script) and body.get("tool_choice") != "none":
                    out = [{"type": "reasoning", "id": f"rs_{rounds}", "summary": [], "encrypted_content": "enc"}]
                    for i, (name, args) in enumerate(script[rounds]):
                        item = {"type": "function_call", "id": f"fc_{rounds}_{i}", "call_id": f"call_r{rounds}_{i}", "name": name, "arguments": json.dumps(args), "status": "completed"}
                        ev({"type": "response.output_item.added", "output_index": i + 1, "item": dict(item, arguments="", status="in_progress")})
                        ev({"type": "response.function_call_arguments.delta", "output_index": i + 1, "item_id": item["id"], "delta": item["arguments"]})
                        ev({"type": "response.output_item.done", "output_index": i + 1, "item": item})
                        out.append(item)
                    ev({"type": "response.completed", "response": {"id": "resp_1", "status": "completed", "output": out}})
                    return
                ev({"type": "response.output_text.delta", "item_id": "msg_1", "output_index": 0, "content_index": 0, "delta": tool_answer(results), "logprobs": []})
                ev({"type": "response.completed", "response": {"id": "resp_1", "status": "completed", "output": []}})
                return
            ev({"type": "response.web_search_call.searching", "output_index": 0, "item_id": "ws_1"}); time.sleep(0.5)
            for t in self.answer:
                time.sleep(delay)
                ev({"type": "response.output_text.delta", "item_id": "msg_1", "output_index": 1, "content_index": 0, "delta": t, "logprobs": []})
            ev({"type": "response.output_text.annotation.added", "item_id": "msg_1", "output_index": 1, "content_index": 0, "annotation_index": 0,
                "annotation": {"type": "url_citation", "start_index": 8, "end_index": 20, "url": "https://www.imdb.com/title/tt0000001/", "title": "The Raja Saab (2026) - IMDb"}})
            ev({"type": "response.completed", "response": {"id": "resp_1", "status": "completed", "output": []}})
            return
        if "-tts:" in self.path or self.path.startswith("/v1/text-to-speech/"):
            # Speech: a soft 24 kHz voice-like tone, as long as the text would take to say, in chunks.
            import math, base64, struct
            if "-tts:" in self.path:
                text = body["contents"][0]["parts"][0]["text"]
            else:
                text = body.get("text", "")
            secs = max(0.5, len(text) * 0.065)
            n = int(24000 * secs)
            def pcm(a, b):
                return b"".join(struct.pack("<h", int(6000 * math.sin(2 * math.pi * 180 * i / 24000)
                                                       * (0.6 + 0.4 * math.sin(2 * math.pi * 3 * i / 24000)))) for i in range(a, b))
            time.sleep(0.25)
            step = 4800
            if "-tts:" in self.path:
                self.sse_start()
                for a0 in range(0, n, step):
                    self.send({"candidates": [{"content": {"parts": [{"inlineData": {"mimeType": "audio/L16;codec=pcm;rate=24000",
                               "data": base64.b64encode(pcm(a0, min(n, a0 + step))).decode()}}]}}]})
                    time.sleep(0.03)
                self.wfile.flush()
            else:
                self.send_response(200)
                self.send_header("Content-Type", "audio/pcm")
                self.send_header("Connection", "close")
                self.end_headers()
                for a0 in range(0, n, step):
                    self.wfile.write(pcm(a0, min(n, a0 + step))); self.wfile.flush(); time.sleep(0.03)
            self.close_connection = True
            return
        if ":streamGenerateContent" in self.path:
            if bad: return self.json(400, {"error": {"code": 400, "message": "API key not valid. Please pass a valid API key.", "status": "INVALID_ARGUMENT"}})
            q, rounds, results = gemini_state(body)
            script = script_for(q)
            if script is not None and body.get("tools"):
                if any("google_search" in t for t in body["tools"]) and any("functionDeclarations" in t for t in body["tools"]) and not body.get("toolConfig", {}).get("includeServerSideToolInvocations"):
                    return self.json(400, {"error": {"code": 400, "message": "Built-in tools ({google_search}) and Custom tools (Function Calling) cannot be combined in the same request.", "status": "INVALID_ARGUMENT"}})
                self.sse_start()
                mode = body.get("toolConfig", {}).get("functionCallingConfig", {}).get("mode")
                if rounds < len(script) and mode != "NONE":
                    parts = [{"text": "", "thoughtSignature": f"sig{rounds}"}]
                    parts += [{"functionCall": {"name": n, "args": a, "id": f"fc{rounds}{i}"}, "thoughtSignature": f"sig{rounds}{i}"} for i, (n, a) in enumerate(script[rounds])]
                    self.send({"candidates": [{"content": {"parts": parts, "role": "model"}, "finishReason": "STOP"}]})
                    return
                self.send({"candidates": [{"content": {"parts": [{"text": tool_answer(results)}], "role": "model"}, "finishReason": "STOP"}]})
                return
            self.sse_start()
            for i, t in enumerate(self.answer):
                time.sleep(delay)
                c = {"content": {"parts": [{"text": t}], "role": "model"}}
                if i == len(self.answer) - 1:
                    c["finishReason"] = "STOP"
                    c["groundingMetadata"] = {"webSearchQueries": ["The Raja Saab cast", "Prabhas Raja Saab"],
                                              "searchEntryPoint": {"renderedContent": "<div></div>"},
                                              "groundingChunks": [{"web": {"uri": "https://vertexaisearch.cloud.google.com/grounding-api-redirect/abc", "title": "wikipedia.org"}}]}
                self.send({"candidates": [c]})
            return
        if self.path.startswith("/v1/images:annotate"):
            if bad: return self.json(400, {"error": {"code": 400, "message": "API key not valid.", "status": "INVALID_ARGUMENT"}})
            return self.json(200, {"responses": [{"webDetection": {
                "webEntities": [{"entityId": "/m/0abc", "score": 1.2, "description": "Prabhas"}, {"entityId": "/m/0def", "score": 0.8, "description": "The Raja Saab"}],
                "bestGuessLabels": [{"label": "the raja saab prabhas", "languageCode": "en"}],
                "pagesWithMatchingImages": [{"url": "https://example.com/raja-saab-stills", "pageTitle": "<b>The Raja Saab</b> stills"}]}}]})
        self.json(404, {"error": {"message": "not found"}})

ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
