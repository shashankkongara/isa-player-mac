//
//  ISAAssistantSelfTest.swift
//  ISA Player
//
//  Checks for the assistant's pure parts, run inside the app (`script-message isa-assistant
//  selftest <file>`), because the app has no unit test target: file-name parsing, the three
//  request bodies, and the three stream parsers fed with sample events in each provider's format.
//

import Foundation

enum ISAAssistantSelfTest {
  static func run(to path: String) {
    var lines: [String] = []
    var failures = 0
    func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
      if !ok { failures += 1 }
      lines.append((ok ? "PASS " : "FAIL ") + name + (ok ? "" : "  → " + detail()))
    }

    // File names.
    let names: [(String, String?, ISAMediaName)] = [
      ("The.Raja.Saab.2026.2160p.NF.WEB-DL.DDP5.1.Atmos.DV.H265-OlaM.mkv", nil, .init(title: "The Raja Saab", year: "2026")),
      ("Dhurandhar.2025.2160p.JHS.WEB-DL.Hindi.DDP5.1.Atmos.DV.HDR10+.H.265-HDHub4u.mkv", nil, .init(title: "Dhurandhar", year: "2025")),
      ("Suits.S04E06.1080p.BluRay.REMUX.AVC.DTS-HD.MA.5.1-EPSiLON.mkv", nil, .init(title: "Suits", season: 4, episode: 6)),
      ("Suits-S04E06-head.mkv", nil, .init(title: "Suits", season: 4, episode: 6)),
      ("bkd-322-4k.mp4", nil, .init(title: "BKD-322", code: "BKD-322")),
      ("bkd-322-first5min.mp4", nil, .init(title: "BKD-322", code: "BKD-322")),
      ("MEYD-532-first5min.mp4", nil, .init(title: "MEYD-532", code: "MEYD-532")),
      ("BKD-322un.mp4", nil, .init(title: "BKD-322", code: "BKD-322")),
      ("Oppenheimer (2023) [2160p] [4K] [WEB] [5.1] [YTS.MX].mkv", nil, .init(title: "Oppenheimer", year: "2023")),
      ("Hridayapoorvam 2025 Malayalam 2160p AMZN WEB-DL DDP5.1 H.265.mkv", nil, .init(title: "Hridayapoorvam", year: "2025")),
      ("1917.2019.1080p.BluRay.x264.mkv", nil, .init(title: "1917", year: "2019")),
      ("Breaking Bad - 3x07 - One Minute.mkv", nil, .init(title: "Breaking Bad", season: 3, episode: 7)),
      ("S02E05.mkv", "The Office (US) Season 2", .init(title: "The Office", season: 2, episode: 5)),
      ("Son.of.Sardaar.2.2025.1080p.WEB-DL.mkv", nil, .init(title: "Son of Sardaar 2", year: "2025")),
      ("RajaSaab-DV-head.mkv", nil, .init(title: "RajaSaab")),
      ("Suits (2011) S04E08 1080p BluRay REMUX x264 AVC [Org JC Hindi DDP 2.0 ~ 224kbps + English DTS-HDMA 5.1] ESub ~ NOGRP.mkv", nil,
       .init(title: "Suits", year: "2011", season: 4, episode: 8)),
    ]
    for (file, folder, want) in names {
      let got = ISAMediaName.parse(fileName: file, folderName: folder)
      check("parse \(file)", got == want, "got \(got)")
    }

    // Request bodies.
    let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])
    let request = ISAAssistantRequest(model: "", system: "SYS", turns: [
      .init(role: .user, text: "first"), .init(role: .assistant, text: "answer"),
      .init(role: .user, text: "who?", jpeg: jpeg)])
    var r = request; r.model = "claude-opus-5-5"
    let a = ISAAnthropicClient().makeBody(r)
    let aMsgs = a["messages"] as? [[String: Any]] ?? []
    let aLast = aMsgs.last?["content"] as? [[String: Any]] ?? []
    check("frame: who is in this frame", ISAAssistant.wantsFrame("Who is in this frame?"))
    check("frame: not for 'what is this movie about'", !ISAAssistant.wantsFrame("What is this movie about?"))
    check("frame: what is this place", ISAAssistant.wantsFrame("What is this place?"))
    check("anthropic body: system, stream, 3 messages", a["system"] as? String == "SYS" && a["stream"] as? Bool == true && aMsgs.count == 3)
    check("anthropic body: image block before text", aLast.first?["type"] as? String == "image" && aLast.last?["type"] as? String == "text"
          && (aLast.first?["source"] as? [String: Any])?["media_type"] as? String == "image/jpeg")
    check("anthropic body: web search 20260318 on opus 5.5", ((a["tools"] as? [[String: Any]])?.first?["type"] as? String) == "web_search_20260318")
    check("anthropic body: no temperature/thinking budget/tool_choice", a["temperature"] == nil && a["thinking"] == nil && a["tool_choice"] == nil)
    check("anthropic body: fallbacks default on opus 5.5", a["fallbacks"] as? String == "default")
    check("anthropic web search type for haiku 4.5", ISAAnthropicClient.webSearchType(for: "claude-haiku-4-5-20251001") == "web_search_20250305")
    check("anthropic web search type for opus 4.8", ISAAnthropicClient.webSearchType(for: "claude-opus-4-8") == "web_search_20260318")
    check("anthropic no fallbacks on haiku 5.5", !ISAAnthropicClient.supportsFallbacks("claude-haiku-5-5"))

    r.model = "gpt-6.2-sol"
    let o = ISAOpenAIClient().makeBody(r)
    let oInput = o["input"] as? [[String: Any]] ?? []
    let oLast = oInput.last?["content"] as? [[String: Any]] ?? []
    check("openai body: instructions, store false, web_search", o["instructions"] as? String == "SYS" && o["store"] as? Bool == false
          && ((o["tools"] as? [[String: Any]])?.first?["type"] as? String) == "web_search")
    check("openai body: assistant turn as plain string", oInput[1]["content"] is String)
    check("openai body: input_text + input_image data URL", oLast.first?["type"] as? String == "input_text"
          && (oLast.last?["image_url"] as? String)?.hasPrefix("data:image/jpeg;base64,") == true)

    r.model = "gemini-4-hydrogen"
    let g = ISAGeminiClient().makeBody(r)
    let gContents = g["contents"] as? [[String: Any]] ?? []
    let gLast = gContents.last?["parts"] as? [[String: Any]] ?? []
    check("gemini body: system_instruction, roles user/model/user", (g["system_instruction"] as? [String: Any]) != nil
          && gContents.map { $0["role"] as? String ?? "" } == ["user", "model", "user"])
    check("gemini body: inline_data jpeg + google_search", (gLast.first?["inline_data"] as? [String: Any])?["mime_type"] as? String == "image/jpeg"
          && (g["tools"] as? [[String: Any]])?.first?["google_search"] != nil)

    // Stream parsers.
    func json(_ s: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] ?? [:] }
    func texts(_ events: [ISAAssistantEvent]) -> String {
      events.compactMap { if case .text(let t) = $0 { return t } else { return nil } }.joined()
    }
    func sources(_ events: [ISAAssistantEvent]) -> [String] {
      events.compactMap { if case .source(let s) = $0 { return s.url } else { return nil } }
    }

    let ap = ISAAnthropicStreamParser()
    var aEvents: [ISAAssistantEvent] = []
    for s in [
      #"{"type":"message_start","message":{"id":"msg_1","type":"message","role":"assistant","content":[]}}"#,
      #"{"type":"content_block_start","index":0,"content_block":{"type":"server_tool_use","id":"srvtoolu_1","name":"web_search","input":{}}}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta","partial_json":"{\"query\":\"raja saab cast\"}"}}"#,
      #"{"type":"content_block_stop","index":0}"#,
      #"{"type":"content_block_start","index":1,"content_block":{"type":"web_search_tool_result","tool_use_id":"srvtoolu_1","content":[{"type":"web_search_result","url":"https://en.wikipedia.org/wiki/The_Raja_Saab","title":"The Raja Saab - Wikipedia","encrypted_content":"x"}]}}"#,
      #"{"type":"content_block_stop","index":1}"#,
      #"{"type":"content_block_start","index":2,"content_block":{"type":"text","text":""}}"#,
      #"{"type":"content_block_delta","index":2,"delta":{"type":"text_delta","text":"That is "}}"#,
      #"{"type":"content_block_delta","index":2,"delta":{"type":"citations_delta","citation":{"type":"web_search_result_location","url":"https://en.wikipedia.org/wiki/The_Raja_Saab","title":"The Raja Saab - Wikipedia","cited_text":"Prabhas","encrypted_index":"y"}}}"#,
      #"{"type":"content_block_delta","index":2,"delta":{"type":"text_delta","text":"Prabhas."}}"#,
      #"{"type":"content_block_stop","index":2}"#,
      #"{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":12}}"#,
      #"{"type":"message_stop"}"#,
    ] { aEvents += (try? ap.handle(json(s))) ?? [] }
    check("anthropic stream: text", texts(aEvents) == "That is Prabhas.", texts(aEvents))
    check("anthropic stream: sources", sources(aEvents).contains("https://en.wikipedia.org/wiki/The_Raja_Saab"))
    check("anthropic stream: blocks kept for pause_turn", ap.blocksForResume().count == 3
          && (ap.blocksForResume()[0]["input"] as? [String: Any])?["query"] as? String == "raja saab cast")
    let refusal = ISAAnthropicStreamParser()
    _ = try? refusal.handle(json(#"{"type":"message_delta","delta":{"stop_reason":"refusal","stop_details":{"type":"refusal","category":null,"explanation":"declined"}}}"#))
    check("anthropic stream: refusal stop reason", refusal.stopReason == "refusal" && refusal.refusalExplanation == "declined")
    var threw = false
    do { _ = try ISAAnthropicStreamParser().handle(json(#"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#)) }
    catch { threw = error.localizedDescription == "Overloaded" }
    check("anthropic stream: error event", threw)

    let op = ISAOpenAIStreamParser()
    var oEvents: [ISAAssistantEvent] = []
    for s in [
      #"{"type":"response.created","response":{"id":"resp_1","status":"in_progress"},"sequence_number":0}"#,
      #"{"type":"response.web_search_call.searching","output_index":0,"item_id":"ws_123","sequence_number":1}"#,
      #"{"type":"response.output_text.delta","item_id":"msg_1","output_index":1,"content_index":0,"delta":"Hi","sequence_number":4,"logprobs":[]}"#,
      #"{"type":"response.output_text.delta","item_id":"msg_1","output_index":1,"content_index":0,"delta":" there","sequence_number":5,"logprobs":[]}"#,
      #"{"type":"response.output_text.annotation.added","item_id":"msg_1","output_index":1,"content_index":0,"annotation_index":0,"annotation":{"type":"url_citation","start_index":0,"end_index":2,"url":"https://example.com/a","title":"A"},"sequence_number":6}"#,
      #"{"type":"response.completed","response":{"id":"resp_1","status":"completed","output":[]},"sequence_number":9}"#,
    ] { oEvents += (try? op.handle(json(s))) ?? [] }
    check("openai stream: text", texts(oEvents) == "Hi there", texts(oEvents))
    check("openai stream: url_citation source", sources(oEvents) == ["https://example.com/a"])
    check("openai stream: completed", op.finished)
    threw = false
    do { _ = try ISAOpenAIStreamParser().handle(json(#"{"type":"response.failed","response":{"status":"failed","error":{"code":"server_error","message":"The model failed to generate a response."}}}"#)) }
    catch { threw = error.localizedDescription == "The model failed to generate a response." }
    check("openai stream: response.failed", threw)

    let gp = ISAGeminiStreamParser()
    var gEvents: [ISAAssistantEvent] = []
    for s in [
      #"{"candidates":[{"content":{"parts":[{"text":"Spain won "}],"role":"model"}}]}"#,
      #"{"candidates":[{"content":{"parts":[{"text":"Euro 2024."}],"role":"model"},"finishReason":"STOP","groundingMetadata":{"webSearchQueries":["UEFA Euro 2024 winner"],"searchEntryPoint":{"renderedContent":"<div></div>"},"groundingChunks":[{"web":{"uri":"https://vertexaisearch.cloud.google.com/grounding-api-redirect/abc","title":"aljazeera.com"}}],"groundingSupports":[{"segment":{"startIndex":0,"endIndex":10,"text":"Spain won"},"groundingChunkIndices":[0]}]}}]}"#,
    ] { gEvents += (try? gp.handle(json(s))) ?? [] }
    gEvents += gp.finish()
    check("gemini stream: text", texts(gEvents) == "Spain won Euro 2024.", texts(gEvents))
    check("gemini stream: grounding source + suggestions", sources(gEvents).count == 1
          && gEvents.contains { if case .searchSuggestions(let q) = $0 { return q == ["UEFA Euro 2024 winner"] } else { return false } })
    let gBlocked = ISAGeminiStreamParser()
    let blocked = (try? gBlocked.handle(json(#"{"promptFeedback":{"blockReason":"SAFETY"}}"#))) ?? []
    check("gemini stream: blocked prompt", blocked.contains { if case .refusal = $0 { return true } else { return false } })

    // Vision parse.
    let v = ISAVisionLookup.parse(json(#"{"webEntities":[{"entityId":"/m/02p7_j8","score":1.44225,"description":"Prabhas"}],"pagesWithMatchingImages":[{"url":"https://example.com/still","pageTitle":"<b>The Raja Saab</b> still"}],"bestGuessLabels":[{"label":"prabhas raja saab","languageCode":"en"}]}"#))
    check("vision parse", v.entities.first?.0 == "Prabhas" && v.pages.first?.title == "The Raja Saab still" && v.bestGuesses == ["prabhas raja saab"],
          "\(v.summary)")

    // Error text never contains the request's key (built only from the body).
    let msg = ISAAssistantHTTP.errorMessage(status: 401, body: Data(#"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#.utf8))
    check("error message from body", msg.contains("invalid x-api-key") && msg.contains("401"), msg)

    // Speed settings: quick answers by default, more thinking and searching for "Search deeper".
    var fastA = request; fastA.model = "claude-opus-5-5"
    let fa = ISAAnthropicClient().makeBody(fastA)
    var deepA = fastA; deepA.fast = false
    let da = ISAAnthropicClient().makeBody(deepA)
    check("anthropic fast: effort low, 2 searches", (fa["output_config"] as? [String: Any])?["effort"] as? String == "low"
          && ((fa["tools"] as? [[String: Any]])?.first?["max_uses"] as? Int) == 2)
    check("anthropic deeper: effort high, 6 searches", (da["output_config"] as? [String: Any])?["effort"] as? String == "high"
          && ((da["tools"] as? [[String: Any]])?.first?["max_uses"] as? Int) == 6)
    var oldA = fastA; oldA.model = "claude-haiku-4-5"
    check("anthropic: no effort on haiku 4.5", ISAAnthropicClient().makeBody(oldA)["output_config"] == nil)
    var fg = request; fg.model = "gemini-3.8-flash"
    let gThink = ((ISAGeminiClient().makeBody(fg)["generationConfig"] as? [String: Any])?["thinkingConfig"] as? [String: Any])?["thinkingLevel"] as? String
    check("gemini fast: thinkingLevel low", gThink == "low", "\(gThink ?? "nil")")
    fg.model = "gemini-2.5-flash"
    check("gemini 2.5: no thinkingLevel", ISAGeminiClient().makeBody(fg)["generationConfig"] == nil)
    var fo = request; fo.model = "gpt-6.2-sol"
    check("openai fast: reasoning low", (ISAOpenAIClient().makeBody(fo)["reasoning"] as? [String: Any])?["effort"] as? String == "low")
    fo.model = "gpt-4.1"
    check("openai gpt-4.1: no reasoning", ISAOpenAIClient().makeBody(fo)["reasoning"] == nil)

    // Friendly model names.
    for (id, want) in [("gemini-3.8-flash", "Gemini 3.8 Flash"), ("claude-opus-5-5", "Claude Opus 5.5"), ("gpt-6.2-sol", "GPT-6.2 Sol"),
                       ("claude-haiku-4-5-20251001", "Claude Haiku 4.5"), ("models/gemini-4-hydrogen", "Gemini 4 Hydrogen"),
                       ("claude-fable-5-2", "Claude Fable 5.2"), ("gpt-6-luna", "GPT-6 Luna")] {
      let got = ISAAssistantProviderID.prettyModel(id)
      check("model name \(id)", got == want, got)
    }
    check("source site name", ISAAssistantChatRenderer.siteName(.init(url: "https://vertexaisearch.cloud.google.com/grounding-api-redirect/x", title: "wikipedia.org")) == "wikipedia.org"
          && ISAAssistantChatRenderer.siteName(.init(url: "https://en.wikipedia.org/wiki/X", title: "X – Wikipedia")) == "wikipedia.org")

    // Black border trimmed from a frame (letterbox 1280x720 with a 1280x540 picture).
    if let ctx = CGContext(data: nil, width: 1280, height: 720, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
      ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 1280, height: 720))
      ctx.setFillColor(CGColor(red: 0.6, green: 0.4, blue: 0.3, alpha: 1)); ctx.fill(CGRect(x: 0, y: 90, width: 1280, height: 540))
      if let img = ctx.makeImage() {
        let rect = ISAAssistantFrameGrabber.contentRect(img)
        check("black bars trimmed", rect.map { abs($0.height - 540) < 16 && $0.width > 1270 } ?? false, "\(String(describing: rect))")
      }
      ctx.setFillColor(CGColor(red: 0.6, green: 0.4, blue: 0.3, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 1280, height: 720))
      if let img = ctx.makeImage() { check("full frame left whole", ISAAssistantFrameGrabber.contentRect(img) == nil) }
    }

    // What is read aloud: no Markdown, no link targets.
    let spoken = ISAAssistantSpeaker.plain("- **Prabhas** as [Raja Saab](https://x.y)")
    check("speech text plain", spoken == "Prabhas as Raja Saab", spoken)
    check("prompt names Isa and bans guessing", ISAAssistant.systemPrompt.contains("You are Isa")
          && ISAAssistant.systemPrompt.contains("Name only people whose face is clearly visible"))

    lines.append("\n\(lines.count - failures) passed, \(failures) failed")
    try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
  }
}
