# A stand-in for the AI providers, for testing the assistant without API keys or cost.
# Answers like Anthropic (/v1/messages), OpenAI (/v1/responses), Gemini (:streamGenerateContent),
# their model lists, Google Cloud Vision (/v1/images:annotate) and TMDB (/3/...), streaming in each
# provider's event format. Key "bad" gets each provider's 401 error.
#   python3 isa-build/tools/assistant_stub.py [port]          (default 8765)
# Point the Beta at it (and back with `defaults delete com.isaplayer.beta isaAssistantBaseURL.<p>`):
#   defaults write com.isaplayer.beta isaAssistantBaseURL.anthropic http://127.0.0.1:8765
# Each request body is saved (images shortened) to /tmp/isa-stub-<n>-<path>.json.
import json, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
ANSWER = ["This is ", "**Prabhas** as Raja Saab ", "(high confidence): the cast list names him, ",
          "and the image search matches a still of this scene.\n\n- Setting: a roadside eatery at night\n",
          "- Nothing here spoils what comes later."]
count = 0

def shorten(o):
    if isinstance(o, dict): return {k: shorten(v) for k, v in o.items()}
    if isinstance(o, list): return [shorten(v) for v in o]
    if isinstance(o, str) and len(o) > 300: return o[:60] + f"...<{len(o)} chars>"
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
        delay = 0.12
        if self.path.startswith("/v1/messages"):
            if bad: return self.json(401, {"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}})
            self.sse_start()
            self.send({"type": "message_start", "message": {"id": "msg_1", "type": "message", "role": "assistant", "content": [], "model": body.get("model")}}, "message_start")
            self.send({"type": "content_block_start", "index": 0, "content_block": {"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search", "input": {}}}, "content_block_start")
            self.send({"type": "content_block_delta", "index": 0, "delta": {"type": "input_json_delta", "partial_json": "{\"query\":\"The Raja Saab cast\"}"}}, "content_block_delta")
            self.send({"type": "content_block_stop", "index": 0}, "content_block_stop"); time.sleep(0.6)
            self.send({"type": "content_block_start", "index": 1, "content_block": {"type": "web_search_tool_result", "tool_use_id": "srvtoolu_1", "content": [
                {"type": "web_search_result", "url": "https://en.wikipedia.org/wiki/The_Raja_Saab", "title": "The Raja Saab - Wikipedia", "encrypted_content": "x"}]}}, "content_block_start")
            self.send({"type": "content_block_stop", "index": 1}, "content_block_stop")
            self.send({"type": "content_block_start", "index": 2, "content_block": {"type": "text", "text": ""}}, "content_block_start")
            for i, t in enumerate(ANSWER):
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
            ev({"type": "response.web_search_call.searching", "output_index": 0, "item_id": "ws_1"}); time.sleep(0.5)
            for t in ANSWER:
                time.sleep(delay)
                ev({"type": "response.output_text.delta", "item_id": "msg_1", "output_index": 1, "content_index": 0, "delta": t, "logprobs": []})
            ev({"type": "response.output_text.annotation.added", "item_id": "msg_1", "output_index": 1, "content_index": 0, "annotation_index": 0,
                "annotation": {"type": "url_citation", "start_index": 8, "end_index": 20, "url": "https://www.imdb.com/title/tt0000001/", "title": "The Raja Saab (2026) - IMDb"}})
            ev({"type": "response.completed", "response": {"id": "resp_1", "status": "completed", "output": []}})
            return
        if ":streamGenerateContent" in self.path:
            if bad: return self.json(400, {"error": {"code": 400, "message": "API key not valid. Please pass a valid API key.", "status": "INVALID_ARGUMENT"}})
            self.sse_start()
            for i, t in enumerate(ANSWER):
                time.sleep(delay)
                c = {"content": {"parts": [{"text": t}], "role": "model"}}
                if i == len(ANSWER) - 1:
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
