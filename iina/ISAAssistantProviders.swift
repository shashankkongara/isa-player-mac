//
//  ISAAssistantProviders.swift
//  ISA Player
//
//  The AI assistant's connection to the model providers: one protocol, three clients (Anthropic
//  Messages API, OpenAI Responses API, Google Gemini generateContent), each streaming over
//  URLSession and each with the provider's own web search switched on. Also the two helper
//  services: Google Cloud Vision (reverse image lookup) and TMDB (title, overview, cast).
//
//  Nothing here touches the player or the main thread. API keys are passed in per call (they live
//  in the Keychain, see ISAAssistantKeychain) and never logged.
//

import Foundation

// MARK: - Common types

enum ISAAssistantProviderID: String, CaseIterable {
  case anthropic, openai, gemini

  var displayName: String {
    switch self {
    case .anthropic: return "Claude"
    case .openai: return "OpenAI"
    case .gemini: return "Gemini"
    }
  }

  /// A short hint shown beside a model in the picker ("fast" / "best"), from each provider's docs.
  static func hint(for model: String) -> String? {
    let fast = ["claude-haiku", "gpt-6-luna", "gpt-6.1-terra", "gemini-4-hydrogen", "flash"]
    let best = ["claude-fable", "claude-opus", "gpt-6.3-astra", "gemini-4-carbon", "gemini-4-neon"]
    if fast.contains(where: { model.contains($0) }) { return "fast" }
    if best.contains(where: { model.contains($0) }) { return "best" }
    return nil
  }

  /// "gemini-3.8-flash" → "Gemini 3.8 Flash", "claude-opus-5-5" → "Claude Opus 5.5", "gpt-6.2-sol" → "GPT-6.2 Sol".
  static func prettyModel(_ id: String) -> String {
    var name = id.hasPrefix("models/") ? String(id.dropFirst(7)) : id
    // Claude ids write versions with dashes (opus-5-5); drop a trailing date.
    if let r = name.range(of: #"-\d{8}$"#, options: .regularExpression) { name.removeSubrange(r) }
    if name.hasPrefix("claude-") {
      name = name.replacingOccurrences(of: #"-(\d+)-(\d)(?=$|-)"#, with: "-$1.$2", options: .regularExpression)
    }
    if name.lowercased().hasPrefix("gpt-") {
      let rest = name.dropFirst(4).split(separator: "-", maxSplits: 1).map(String.init)
      return "GPT-" + rest[0] + (rest.count > 1 ? " " + rest[1].split(separator: "-").map { $0.capitalized }.joined(separator: " ") : "")
    }
    return name.split(separator: "-").map { part -> String in
      let p = String(part)
      return p.first?.isNumber == true ? p : p.prefix(1).uppercased() + p.dropFirst()
    }.joined(separator: " ")
  }

  /// Used when the model list can't be fetched and nothing was chosen.
  var defaultModel: String {
    switch self {
    case .anthropic: return "claude-opus-5-5"
    case .openai: return "gpt-6.2-sol"
    case .gemini: return "gemini-4-hydrogen"
    }
  }

  /// Shown in the model menu before the list has been fetched with the key.
  var suggestedModels: [String] {
    switch self {
    case .anthropic: return ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5", "claude-fable-5-2"]
    case .openai: return ["gpt-6.2-sol", "gpt-6.3-astra", "gpt-6.1-terra", "gpt-6-luna"]
    case .gemini: return ["gemini-4-hydrogen", "gemini-4-neon", "gemini-4-carbon", "gemini-3.5-flash-lite"]
    }
  }

  var keyHint: String {
    switch self {
    case .anthropic: return "sk-ant-… from console.anthropic.com"
    case .openai: return "sk-… from platform.openai.com"
    case .gemini: return "AIza… from aistudio.google.com"
    }
  }

  func makeClient() -> ISAAssistantProvider {
    switch self {
    case .anthropic: return ISAAnthropicClient()
    case .openai: return ISAOpenAIClient()
    case .gemini: return ISAGeminiClient()
    }
  }
}

struct ISAAssistantTurn {
  enum Role { case user, assistant }
  var role: Role
  var text: String
  /// JPEG of the paused frame (only ever sent with the newest question).
  var jpeg: Data? = nil
}

struct ISAAssistantRequest {
  var model: String
  var system: String
  var turns: [ISAAssistantTurn]
  var webSearch = true
  /// Quick answers: the lowest thinking level the model takes and fewer search rounds.
  /// Off for "Search deeper".
  var fast = true
  /// Isa's tools (look at the frame, read the dialogue, control the player) and who runs them.
  var tools: [ISAToolSpec] = []
  var toolHandler: ISAToolHandler? = nil
  /// Tool rounds before the model must answer.
  var maxToolRounds = 6
}

/// One tool round: the calls the model made, run in order, with results in the same order.
enum ISAToolLoop {
  static func run(_ calls: [ISAToolCall], handler: ISAToolHandler?) async -> [ISAToolResult] {
    var results: [ISAToolResult] = []
    for call in calls {
      if Task.isCancelled { results.append(.init(text: "Cancelled.", isError: true)); continue }
      results.append(await handler?(call) ?? .init(text: "Tools are not available.", isError: true))
    }
    return results
  }

  static func parseArgs(_ json: String?) -> [String: Any] {
    guard let json, let data = json.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
    return obj
  }
}

struct ISAAssistantSource: Equatable {
  var url: String
  var title: String?
}

enum ISAAssistantEvent {
  case text(String)
  /// What the model is doing ("Searching the web…").
  case status(String)
  case source(ISAAssistantSource)
  /// Google Search suggestions to show with a grounded Gemini answer (terms of use).
  case searchSuggestions([String])
  /// The model or a safety system declined; the text says why when the provider tells.
  case refusal(String?)
  /// The answer stopped early (length limit); text so far is kept.
  case truncated(String)
}

struct ISAAssistantError: LocalizedError {
  let message: String
  var errorDescription: String? { message }
  init(_ message: String) { self.message = message }
}

protocol ISAAssistantProvider {
  var id: ISAAssistantProviderID { get }
  func stream(_ request: ISAAssistantRequest, key: String) -> AsyncThrowingStream<ISAAssistantEvent, Error>
  func listModels(key: String) async throws -> [String]
}

/// Builds the HTTP request; separate so the test hook can check request bodies without a network.
protocol ISAAssistantRequestBuilding {
  func makeBody(_ request: ISAAssistantRequest) -> [String: Any]
}

// MARK: - Shared plumbing

enum ISAAssistantHTTP {
  static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 120
    config.timeoutIntervalForResource = 600
    config.httpAdditionalHeaders = ["User-Agent": "ISA-Player-Beta-Assistant"]
    return URLSession(configuration: config)
  }()

  /// Base URL for a provider; a hidden defaults key points it elsewhere for tests
  /// (`defaults write com.isaplayer.beta isaAssistantBaseURL.anthropic http://127.0.0.1:8765`).
  static func base(_ key: String, _ standard: String) -> String {
    let override = UserDefaults.standard.string(forKey: "isaAssistantBaseURL.\(key)") ?? ""
    return override.isEmpty ? standard : override.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
  }

  static func jsonRequest(_ url: URL, body: [String: Any], headers: [String: String]) throws -> URLRequest {
    var r = URLRequest(url: url)
    r.httpMethod = "POST"
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
    r.httpBody = try JSONSerialization.data(withJSONObject: body)
    return r
  }

  /// The provider's own error text from an error body (any of the three shapes), never the key.
  static func errorMessage(status: Int, body: Data) -> String {
    var text: String?
    if let json = try? JSONSerialization.jsonObject(with: body) {
      text = findMessage(json)
    }
    if text == nil, let raw = String(data: body.prefix(400), encoding: .utf8), !raw.isEmpty { text = raw }
    let prefix: String
    // Gemini answers a wrong key with 400 API_KEY_INVALID.
    let keyRejected = (text ?? "").range(of: "api key not valid|api_key_invalid|invalid api key", options: [.regularExpression, .caseInsensitive]) != nil
    switch status {
    case 400 where keyRejected: prefix = "The key was not accepted (\(status))"
    case 401, 403: prefix = "The key was not accepted (\(status))"
    case 404: prefix = "Not found (404) – check the model name"
    case 429: prefix = "Too many requests or no credit left (429)"
    case 500...599: prefix = "The provider had a problem (\(status))"
    default: prefix = "Request failed (\(status))"
    }
    return text.map { "\(prefix): \($0)" } ?? prefix
  }

  static func findMessage(_ json: Any) -> String? {
    if let dict = json as? [String: Any] {
      if let error = dict["error"] {
        if let s = error as? String { return s }
        if let m = findMessage(error) { return m }
      }
      if let m = dict["message"] as? String { return m }
    } else if let array = json as? [Any] {
      for item in array { if let m = findMessage(item) { return m } }
    }
    return nil
  }

  /// Opens the request and yields the JSON object of every `data:` line of the server-sent events.
  static func events(_ request: URLRequest) -> AsyncThrowingStream<[String: Any], Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          let (bytes, response) = try await session.bytes(for: request)
          let status = (response as? HTTPURLResponse)?.statusCode ?? 0
          if status != 200 {
            var body = Data()
            for try await b in bytes { body.append(b); if body.count > 64 * 1024 { break } }
            throw ISAAssistantError(errorMessage(status: status, body: body))
          }
          for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload.isEmpty || payload == "[DONE]" { continue }
            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            continuation.yield(json)
          }
          continuation.finish()
        } catch {
          continuation.finish(throwing: error is CancellationError ? error : friendly(error))
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  static func getJSON(_ url: URL, headers: [String: String]) async throws -> Any {
    var r = URLRequest(url: url)
    for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
    let (data, response): (Data, URLResponse)
    do { (data, response) = try await session.data(for: r) } catch { throw friendly(error) }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw ISAAssistantError(errorMessage(status: status, body: data)) }
    return try JSONSerialization.jsonObject(with: data)
  }

  static func postJSON(_ url: URL, body: [String: Any], headers: [String: String]) async throws -> Any {
    let r = try jsonRequest(url, body: body, headers: headers)
    let (data, response): (Data, URLResponse)
    do { (data, response) = try await session.data(for: r) } catch { throw friendly(error) }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw ISAAssistantError(errorMessage(status: status, body: data)) }
    return try JSONSerialization.jsonObject(with: data)
  }

  static func friendly(_ error: Error) -> Error {
    if let e = error as? URLError {
      switch e.code {
      case .notConnectedToInternet: return ISAAssistantError("No internet connection.")
      case .timedOut: return ISAAssistantError("The provider took too long to answer.")
      case .cannotFindHost, .cannotConnectToHost: return ISAAssistantError("Couldn't reach the provider (\(e.localizedDescription)).")
      default: return ISAAssistantError(e.localizedDescription)
      }
    }
    return error
  }
}

// MARK: - Anthropic (Messages API)

struct ISAAnthropicClient: ISAAssistantProvider, ISAAssistantRequestBuilding {
  let id = ISAAssistantProviderID.anthropic
  static let version = "2026-10-21"

  /// Models that take the server-side refusal fallback (`fallbacks: "default"`).
  static func supportsFallbacks(_ model: String) -> Bool {
    ["claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5", "claude-fable-5-2", "claude-fable-5-1"].contains { model == $0 || model.hasPrefix($0 + "-") }
  }

  /// `output_config.effort`: Opus 4.5+, Sonnet 4.6+, Haiku 5+, Fable / Mythos.
  static func supportsEffort(_ model: String) -> Bool {
    if model.contains("fable") || model.contains("mythos") { return true }
    let parts = model.split(separator: "-")
    guard parts.count >= 3, let major = Int(parts[2]) else { return false }
    let minor = parts.count >= 4 && parts[3].count <= 2 ? Int(parts[3]) ?? 0 : 0
    switch parts[1] {
    case "opus": return major > 4 || (major == 4 && minor >= 5)
    case "sonnet": return major > 4 || (major == 4 && minor >= 6)
    case "haiku": return major >= 5
    default: return false
    }
  }

  /// The dynamic-filtering web search tool needs Claude 4.6 or later (Fable / Mythos included).
  static func webSearchType(for model: String) -> String {
    if model.contains("fable") || model.contains("mythos") { return "web_search_20260318" }
    let parts = model.split(separator: "-")
    // claude-<family>-<major>[-<minor>][-date]
    if parts.count >= 3, let major = Int(parts[2]) {
      let minor = parts.count >= 4 && parts[3].count <= 2 ? Int(parts[3]) ?? 0 : 0
      if major > 4 || (major == 4 && minor >= 6) { return "web_search_20260318" }
      return "web_search_20250305"
    }
    return "web_search_20260318"
  }

  func makeBody(_ request: ISAAssistantRequest) -> [String: Any] {
    var messages: [[String: Any]] = []
    for turn in request.turns {
      switch turn.role {
      case .assistant:
        messages.append(["role": "assistant", "content": turn.text])
      case .user:
        var content: [[String: Any]] = []
        if let jpeg = turn.jpeg {
          content.append(["type": "image",
                          "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]])
        }
        content.append(["type": "text", "text": turn.text])
        messages.append(["role": "user", "content": content])
      }
    }
    var body: [String: Any] = [
      "model": request.model,
      "max_tokens": 16000,
      "stream": true,
      "system": request.system,
      "messages": messages,
    ]
    var tools: [[String: Any]] = request.tools.map {
      ["name": $0.name, "description": $0.description, "input_schema": $0.parameters]
    }
    if request.webSearch {
      tools.append(["type": ISAAnthropicClient.webSearchType(for: request.model), "name": "web_search",
                    "max_uses": request.fast ? 2 : 6])
    }
    if !tools.isEmpty { body["tools"] = tools }
    if ISAAnthropicClient.supportsFallbacks(request.model) { body["fallbacks"] = "default" }
    if ISAAnthropicClient.supportsEffort(request.model) {
      body["output_config"] = ["effort": request.fast ? "low" : "high"]
    }
    return body
  }

  private func headers(_ key: String, model: String?) -> [String: String] {
    var h = ["x-api-key": key, "anthropic-version": ISAAnthropicClient.version]
    if let model, ISAAnthropicClient.supportsFallbacks(model) { h["anthropic-beta"] = "server-side-fallback-2026-07-01" }
    return h
  }

  func stream(_ request: ISAAssistantRequest, key: String) -> AsyncThrowingStream<ISAAssistantEvent, Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          var body = makeBody(request)
          let url = URL(string: ISAAssistantHTTP.base("anthropic", "https://api.anthropic.com") + "/v1/messages")!
          var resumes = 0
          var rounds = 0
          var seenSources = Set<String>()
          while true {
            let parser = ISAAnthropicStreamParser()
            let http = try ISAAssistantHTTP.jsonRequest(url, body: body, headers: headers(key, model: request.model))
            for try await event in ISAAssistantHTTP.events(http) {
              for out in try parser.handle(event) {
                if case .source(let s) = out { if !seenSources.insert(s.url).inserted { continue } }
                continuation.yield(out)
              }
            }
            // The server-side tool loop hit its limit: send the turn back unchanged to continue it.
            if parser.stopReason == "pause_turn", resumes < 4 {
              resumes += 1
              var messages = body["messages"] as? [[String: Any]] ?? []
              messages.append(["role": "assistant", "content": parser.blocksForResume()])
              body["messages"] = messages
              if let container = parser.containerID { body["container"] = container }
              continue
            }
            // Isa's own tools: run them, send the results back, let the model go on.
            if parser.stopReason == "tool_use", !request.tools.isEmpty {
              let blocks = parser.blocksForResume()
              let calls = blocks.filter { $0["type"] as? String == "tool_use" }.map {
                ISAToolCall(id: $0["id"] as? String ?? "", name: $0["name"] as? String ?? "", args: $0["input"] as? [String: Any] ?? [:])
              }
              if !calls.isEmpty {
                rounds += 1
                let results = await ISAToolLoop.run(calls, handler: request.toolHandler)
                try Task.checkCancellation()
                var messages = body["messages"] as? [[String: Any]] ?? []
                messages.append(["role": "assistant", "content": blocks])
                messages.append(["role": "user", "content": zip(calls, results).map { call, r -> [String: Any] in
                  var content: [[String: Any]] = [["type": "text", "text": r.text]]
                  if let jpeg = r.jpeg {
                    content.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]])
                  }
                  var block: [String: Any] = ["type": "tool_result", "tool_use_id": call.id, "content": content]
                  if r.isError { block["is_error"] = true }
                  return block
                }])
                body["messages"] = messages
                if let container = parser.containerID { body["container"] = container }
                // Last round: answer with what there is.
                if rounds >= request.maxToolRounds { body["tool_choice"] = ["type": "none"] }
                continue
              }
            }
            switch parser.stopReason {
            case "refusal": continuation.yield(.refusal(parser.refusalExplanation))
            case "max_tokens": continuation.yield(.truncated("The answer hit the length limit."))
            case "pause_turn": continuation.yield(.truncated("The web search took too many steps."))
            default: break
            }
            break
          }
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  func listModels(key: String) async throws -> [String] {
    let url = URL(string: ISAAssistantHTTP.base("anthropic", "https://api.anthropic.com") + "/v1/models?limit=1000")!
    let json = try await ISAAssistantHTTP.getJSON(url, headers: headers(key, model: nil))
    let data = (json as? [String: Any])?["data"] as? [[String: Any]] ?? []
    return data.compactMap { $0["id"] as? String }
  }
}

/// Turns Anthropic's streaming events into assistant events and keeps the content blocks, so a
/// paused turn (`pause_turn`) can be sent back exactly as it came.
final class ISAAnthropicStreamParser {
  private(set) var stopReason: String?
  private(set) var refusalExplanation: String?
  private(set) var containerID: String?
  private var blocks: [Int: [String: Any]] = [:]
  private var partialJSON: [Int: String] = [:]

  func handle(_ event: [String: Any]) throws -> [ISAAssistantEvent] {
    var out: [ISAAssistantEvent] = []
    switch event["type"] as? String {
    case "message_start":
      if let message = event["message"] as? [String: Any], let c = message["container"] as? [String: Any] {
        containerID = c["id"] as? String ?? containerID
      }
    case "content_block_start":
      guard let index = event["index"] as? Int, let block = event["content_block"] as? [String: Any] else { break }
      blocks[index] = block
      switch block["type"] as? String {
      case "tool_use":
        // Isa's own tool; its input arrives as JSON deltas and is set at content_block_stop.
        blocks[index]?["input"] = [String: Any]()
      case "server_tool_use":
        if block["name"] as? String == "web_search" { out.append(.status("Searching the web…")) }
        else if block["name"] as? String == "web_fetch" { out.append(.status("Reading a page…")) }
      case "web_search_tool_result":
        if let results = block["content"] as? [[String: Any]] {
          for r in results where r["type"] as? String == "web_search_result" {
            if let url = r["url"] as? String { out.append(.source(.init(url: url, title: r["title"] as? String))) }
          }
          out.append(.status("Reading results…"))
        }
      case "text":
        if let text = block["text"] as? String, !text.isEmpty { out.append(.text(text)) }
      case "thinking":
        out.append(.status("Thinking…"))
      default: break
      }
    case "content_block_delta":
      guard let index = event["index"] as? Int, let delta = event["delta"] as? [String: Any] else { break }
      var block = blocks[index] ?? [:]
      switch delta["type"] as? String {
      case "text_delta":
        let t = delta["text"] as? String ?? ""
        block["text"] = (block["text"] as? String ?? "") + t
        out.append(.text(t))
      case "citations_delta":
        if let c = delta["citation"] as? [String: Any] {
          var list = block["citations"] as? [[String: Any]] ?? []
          list.append(c)
          block["citations"] = list
          if let url = c["url"] as? String { out.append(.source(.init(url: url, title: c["title"] as? String))) }
        }
      case "input_json_delta":
        partialJSON[index, default: ""] += delta["partial_json"] as? String ?? ""
      case "thinking_delta":
        block["thinking"] = (block["thinking"] as? String ?? "") + (delta["thinking"] as? String ?? "")
      case "signature_delta":
        block["signature"] = delta["signature"]
      default: break
      }
      blocks[index] = block
    case "content_block_stop":
      if let index = event["index"] as? Int, let json = partialJSON.removeValue(forKey: index),
         let data = json.data(using: .utf8), let input = try? JSONSerialization.jsonObject(with: data) {
        blocks[index]?["input"] = input
      }
    case "message_delta":
      if let delta = event["delta"] as? [String: Any] {
        if let r = delta["stop_reason"] as? String { stopReason = r }
        if let d = delta["stop_details"] as? [String: Any] { refusalExplanation = d["explanation"] as? String }
        if let c = delta["container"] as? [String: Any] { containerID = c["id"] as? String ?? containerID }
      }
    case "error":
      let message = ISAAssistantHTTP.findMessage(event) ?? "The provider reported an error."
      throw ISAAssistantError(message)
    default: break
    }
    return out
  }

  func blocksForResume() -> [[String: Any]] {
    blocks.keys.sorted().compactMap { blocks[$0] }
  }
}

// MARK: - OpenAI (Responses API)

struct ISAOpenAIClient: ISAAssistantProvider, ISAAssistantRequestBuilding {
  let id = ISAAssistantProviderID.openai

  func makeBody(_ request: ISAAssistantRequest) -> [String: Any] {
    var input: [[String: Any]] = []
    for turn in request.turns {
      switch turn.role {
      case .assistant:
        input.append(["role": "assistant", "content": turn.text])
      case .user:
        var content: [[String: Any]] = [["type": "input_text", "text": turn.text]]
        if let jpeg = turn.jpeg {
          content.append(["type": "input_image", "image_url": "data:image/jpeg;base64," + jpeg.base64EncodedString(),
                          "detail": "high"])
        }
        input.append(["role": "user", "content": content])
      }
    }
    var body: [String: Any] = [
      "model": request.model,
      "instructions": request.system,
      "input": input,
      "stream": true,
      "store": false,
    ]
    var tools: [[String: Any]] = request.tools.map {
      ["type": "function", "name": $0.name, "description": $0.description, "parameters": $0.parameters, "strict": false]
    }
    var include: [String] = []
    if request.webSearch {
      tools.append(["type": "web_search"])
      include.append("web_search_call.action.sources")
    }
    if !tools.isEmpty { body["tools"] = tools }
    // Reasoning models: GPT-5 and later, o-series. "low" is the lowest every GPT-6 model accepts.
    let m = request.model.lowercased()
    if m.range(of: #"^(o\d|gpt-([5-9]|\d\d))"#, options: .regularExpression) != nil {
      body["reasoning"] = ["effort": request.fast ? "low" : "medium"]
      // Nothing is stored (store: false), so a tool round carries the reasoning back encrypted.
      if !request.tools.isEmpty { include.append("reasoning.encrypted_content") }
    }
    if !include.isEmpty { body["include"] = include }
    return body
  }

  func stream(_ request: ISAAssistantRequest, key: String) -> AsyncThrowingStream<ISAAssistantEvent, Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          let url = URL(string: ISAAssistantHTTP.base("openai", "https://api.openai.com") + "/v1/responses")!
          var body = makeBody(request)
          var rounds = 0
          while true {
            let http = try ISAAssistantHTTP.jsonRequest(url, body: body, headers: ["Authorization": "Bearer \(key)"])
            let parser = ISAOpenAIStreamParser()
            for try await event in ISAAssistantHTTP.events(http) {
              for out in try parser.handle(event) { continuation.yield(out) }
            }
            if !parser.finished { throw ISAAssistantError("The answer was interrupted.") }
            let calls = parser.functionCalls
            guard !calls.isEmpty, !request.tools.isEmpty else { break }
            rounds += 1
            let results = await ISAToolLoop.run(calls, handler: request.toolHandler)
            try Task.checkCancellation()
            var input = body["input"] as? [[String: Any]] ?? []
            input += ISAOpenAIClient.itemsForNextRound(parser.outputItems)
            for (call, r) in zip(calls, results) {
              var output: Any = r.text
              if let jpeg = r.jpeg {
                output = [["type": "input_text", "text": r.text],
                          ["type": "input_image", "image_url": "data:image/jpeg;base64," + jpeg.base64EncodedString(), "detail": "high"]]
              }
              input.append(["type": "function_call_output", "call_id": call.id, "output": output])
            }
            body["input"] = input
            if rounds >= request.maxToolRounds { body["tool_choice"] = "none" }
          }
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  /// The model's output items sent back as input for the next tool round (nothing is stored on
  /// the server). Web search calls are left out (their results are already in the text); ids of
  /// messages and calls are dropped, reasoning items keep theirs with the encrypted content.
  static func itemsForNextRound(_ items: [[String: Any]]) -> [[String: Any]] {
    items.compactMap { item in
      var i = item
      switch item["type"] as? String {
      case "reasoning": return i["encrypted_content"] == nil ? nil : i
      case "function_call":
        i["id"] = nil; i["status"] = nil
        return i
      case "message":
        i["id"] = nil; i["status"] = nil
        return i
      default: return nil
      }
    }
  }

  func listModels(key: String) async throws -> [String] {
    let url = URL(string: ISAAssistantHTTP.base("openai", "https://api.openai.com") + "/v1/models")!
    let json = try await ISAAssistantHTTP.getJSON(url, headers: ["Authorization": "Bearer \(key)"])
    let data = (json as? [String: Any])?["data"] as? [[String: Any]] ?? []
    let skip = ["image", "realtime", "audio", "transcribe", "tts", "whisper", "embedding", "moderation", "search-api", "live", "dall-e"]
    return data.compactMap { $0["id"] as? String }
      .filter { id in (id.hasPrefix("gpt-") || id.hasPrefix("o")) && !skip.contains { id.contains($0) } }
      .sorted(by: >)
  }
}

final class ISAOpenAIStreamParser {
  private(set) var finished = false
  private var seen = Set<String>()
  /// Every output item of the response, as the server sent it.
  private(set) var outputItems: [[String: Any]] = []

  var functionCalls: [ISAToolCall] {
    outputItems.filter { $0["type"] as? String == "function_call" }.map {
      ISAToolCall(id: $0["call_id"] as? String ?? "", name: $0["name"] as? String ?? "", args: ISAToolLoop.parseArgs($0["arguments"] as? String))
    }
  }

  func handle(_ event: [String: Any]) throws -> [ISAAssistantEvent] {
    switch event["type"] as? String {
    case "response.output_item.done":
      if let item = event["item"] as? [String: Any] { outputItems.append(item) }
    case "response.output_item.added":
      if let item = event["item"] as? [String: Any], item["type"] as? String == "function_call" { return [.status("Working…")] }
    case "response.output_text.delta":
      return [.text(event["delta"] as? String ?? "")]
    case "response.refusal.delta":
      return [.text(event["delta"] as? String ?? "")]
    case "response.refusal.done":
      return [.refusal(nil)]
    case "response.web_search_call.searching", "response.web_search_call.in_progress":
      return [.status("Searching the web…")]
    case "response.output_text.annotation.added":
      if let a = event["annotation"] as? [String: Any], a["type"] as? String == "url_citation",
         let url = a["url"] as? String, seen.insert(url).inserted {
        return [.source(.init(url: url, title: a["title"] as? String))]
      }
    case "response.completed":
      finished = true
      // The full list, in order, when the server includes it.
      if let output = (event["response"] as? [String: Any])?["output"] as? [[String: Any]], !output.isEmpty { outputItems = output }
    case "response.incomplete":
      finished = true
      let reason = ((event["response"] as? [String: Any])?["incomplete_details"] as? [String: Any])?["reason"] as? String
      return reason == "content_filter" ? [.refusal("OpenAI's content filter stopped the answer.")]
                                        : [.truncated("The answer hit the length limit.")]
    case "response.failed":
      let message = ISAAssistantHTTP.findMessage(event["response"] ?? [:]) ?? "The model failed to answer."
      throw ISAAssistantError(message)
    case "error":
      throw ISAAssistantError(ISAAssistantHTTP.findMessage(event) ?? "The provider reported an error.")
    default: break
    }
    return []
  }
}

// MARK: - Google Gemini (generateContent)

struct ISAGeminiClient: ISAAssistantProvider, ISAAssistantRequestBuilding {
  let id = ISAAssistantProviderID.gemini

  func makeBody(_ request: ISAAssistantRequest) -> [String: Any] {
    var contents: [[String: Any]] = []
    for turn in request.turns {
      var parts: [[String: Any]] = []
      if let jpeg = turn.jpeg {
        parts.append(["inline_data": ["mime_type": "image/jpeg", "data": jpeg.base64EncodedString()]])
      }
      parts.append(["text": turn.text])
      contents.append(["role": turn.role == .user ? "user" : "model", "parts": parts])
    }
    var body: [String: Any] = [
      "system_instruction": ["parts": [["text": request.system]]],
      "contents": contents,
    ]
    var tools: [[String: Any]] = []
    var declarations: [[String: Any]] = request.tools.map { t in
      var d: [String: Any] = ["name": t.name, "description": t.description]
      if t.hasParameters { d["parameters"] = t.parameters }
      return d
    }
    let combine = !ISAGeminiClient.cannotCombine.contains(request.model)
    if request.webSearch && !request.tools.isEmpty && !combine {
      declarations.append(ISAGeminiClient.searchWebDeclaration)
    }
    if !declarations.isEmpty { tools.append(["functionDeclarations": declarations]) }
    if request.webSearch && (request.tools.isEmpty || combine) { tools.append(["google_search": [String: Any]()]) }
    if !tools.isEmpty { body["tools"] = tools }
    // Built-in search together with our functions: the server's own search steps come back in
    // the reply and are sent back with the next round (tool context circulation).
    if request.webSearch && !request.tools.isEmpty && combine {
      body["toolConfig"] = ["includeServerSideToolInvocations": true]
    }
    // Gemini 3 and 4 take a thinking level (thinking can't be switched off; "low" is the lowest
    // all of them accept). Without it Gemini 4 thinks at "high".
    if request.model.range(of: #"gemini-([3-9]|\d\d)"#, options: .regularExpression) != nil {
      body["generationConfig"] = ["thinkingConfig": ["thinkingLevel": request.fast ? "low" : "high"]]
    }
    return body
  }

  /// Models that refused Google Search together with functions (this run of the app).
  nonisolated(unsafe) static var cannotCombine = Set<String>()

  static let searchWebDeclaration: [String: Any] = [
    "name": "search_web",
    "description": "Search the web (Google) for background: the title, cast, characters, people, places, facts. Not for what was said or shown at this moment.",
    "parameters": ["type": "object", "properties": ["query": ["type": "string"]], "required": ["query"]],
  ]

  /// `search_web` when the model can't use Google Search beside functions: a separate grounded call.
  private func searchWeb(_ query: String, model: String, key: String,
                         continuation: AsyncThrowingStream<ISAAssistantEvent, Error>.Continuation) async -> ISAToolResult {
    continuation.yield(.status("Searching the web…"))
    var request = ISAAssistantRequest(model: model, system: "Answer from Google Search results with the facts found. Be brief.",
                                      turns: [ISAAssistantTurn(role: .user, text: query)])
    request.webSearch = true
    var text = ""
    do {
      for try await event in stream(request, key: key) {
        switch event {
        case .text(let t): text += t
        case .source(let s): continuation.yield(.source(s))
        default: break
        }
      }
    } catch {
      return .init(text: "Search failed: \(error.localizedDescription)", isError: true)
    }
    return .init(text: text.isEmpty ? "No results." : text)
  }

  private func modelPath(_ model: String) -> String {
    model.hasPrefix("models/") ? model : "models/" + model
  }

  func stream(_ request: ISAAssistantRequest, key: String) -> AsyncThrowingStream<ISAAssistantEvent, Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          let base = ISAAssistantHTTP.base("gemini", "https://generativelanguage.googleapis.com")
          let model = modelPath(request.model).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? request.model
          let url = URL(string: "\(base)/v1beta/\(model):streamGenerateContent?alt=sse")!
          var body = makeBody(request)
          var rounds = 0
          var retriedWithoutCombine = false
          var allQueries: [String] = []
          while true {
            let http = try ISAAssistantHTTP.jsonRequest(url, body: body, headers: ["x-goog-api-key": key])
            let parser = ISAGeminiStreamParser()
            do {
              for try await event in ISAAssistantHTTP.events(http) {
                for out in try parser.handle(event) { continuation.yield(out) }
              }
            } catch let error as ISAAssistantError where !retriedWithoutCombine && rounds == 0 && body["toolConfig"] != nil
                      && error.message.range(of: "combin|built-in tool|server.?side|toolConfig|include_server", options: [.regularExpression, .caseInsensitive]) != nil {
              // This model can't mix Google Search with functions: offer search as a function instead.
              ISAGeminiClient.cannotCombine.insert(request.model)
              retriedWithoutCombine = true
              body = makeBody(request)
              continue
            }
            allQueries += parser.queries.filter { !allQueries.contains($0) }
            let calls = parser.functionCalls
            guard !calls.isEmpty, !request.tools.isEmpty else {
              for out in parser.finish(queries: allQueries) { continuation.yield(out) }
              break
            }
            rounds += 1
            var results: [ISAToolResult] = []
            for call in calls {
              if call.name == ISAGeminiClient.searchWebDeclaration["name"] as? String {
                results.append(await searchWeb(call.args["query"] as? String ?? "", model: request.model, key: key, continuation: continuation))
              } else {
                results += await ISAToolLoop.run([call], handler: request.toolHandler)
              }
            }
            try Task.checkCancellation()
            var contents = body["contents"] as? [[String: Any]] ?? []
            contents.append(["role": "model", "parts": parser.modelParts])
            contents.append(["role": "user", "parts": zip(calls, results).map { call, r -> [String: Any] in
              var response: [String: Any] = ["name": call.name, "response": r.isError ? ["error": r.text] : ["result": r.text]]
              if !call.id.isEmpty { response["id"] = call.id }
              if let jpeg = r.jpeg {
                response["parts"] = [["inlineData": ["mimeType": "image/jpeg", "data": jpeg.base64EncodedString()]]]
              }
              return ["functionResponse": response]
            }])
            body["contents"] = contents
            if rounds >= request.maxToolRounds {
              var config = body["toolConfig"] as? [String: Any] ?? [:]
              config["functionCallingConfig"] = ["mode": "NONE"]
              body["toolConfig"] = config
            }
          }
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  func listModels(key: String) async throws -> [String] {
    let base = ISAAssistantHTTP.base("gemini", "https://generativelanguage.googleapis.com")
    var names: [String] = []
    var token: String?
    repeat {
      var s = "\(base)/v1beta/models?pageSize=1000"
      if let token { s += "&pageToken=" + (token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? token) }
      let json = try await ISAAssistantHTTP.getJSON(URL(string: s)!, headers: ["x-goog-api-key": key]) as? [String: Any] ?? [:]
      for m in json["models"] as? [[String: Any]] ?? [] {
        let methods = m["supportedGenerationMethods"] as? [String] ?? []
        guard methods.contains("generateContent"), let name = m["name"] as? String else { continue }
        let id = name.hasPrefix("models/") ? String(name.dropFirst(7)) : name
        if id.contains("embedding") || id.contains("tts") || id.contains("image") || id.contains("aqa") { continue }
        names.append(id)
      }
      token = json["nextPageToken"] as? String
      if token?.isEmpty == true { token = nil }
    } while token != nil
    return names.sorted(by: >)
  }
}

final class ISAGeminiStreamParser {
  private(set) var queries: [String] = []
  private var seen = Set<String>()
  private var finishReason: String?
  /// The model's parts as received (text merged), sent back unchanged in a tool round: function
  /// calls and the server's own search steps carry thought signatures that must come back.
  private(set) var modelParts: [[String: Any]] = []

  var functionCalls: [ISAToolCall] {
    modelParts.compactMap { part in
      guard let call = part["functionCall"] as? [String: Any], let name = call["name"] as? String else { return nil }
      return ISAToolCall(id: call["id"] as? String ?? "", name: name, args: call["args"] as? [String: Any] ?? [:])
    }
  }

  private func keep(_ part: [String: Any]) {
    let plainText = { (p: [String: Any]) in p.keys.allSatisfy { $0 == "text" } && p["text"] is String }
    if plainText(part), let last = modelParts.last, plainText(last) {
      modelParts[modelParts.count - 1]["text"] = (last["text"] as! String) + (part["text"] as! String)
    } else {
      modelParts.append(part)
    }
  }

  func handle(_ event: [String: Any]) throws -> [ISAAssistantEvent] {
    var out: [ISAAssistantEvent] = []
    if let feedback = event["promptFeedback"] as? [String: Any], let block = feedback["blockReason"] as? String {
      return [.refusal("Gemini blocked the question (\(block)).")]
    }
    if let error = event["error"] {
      throw ISAAssistantError(ISAAssistantHTTP.findMessage(["error": error]) ?? "Gemini reported an error.")
    }
    for candidate in event["candidates"] as? [[String: Any]] ?? [] {
      if let parts = (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] {
        for part in parts {
          keep(part)
          // Thought summaries (if any) are not part of the answer.
          if part["thought"] as? Bool == true { continue }
          if let t = part["text"] as? String { out.append(.text(t)) }
          if part["functionCall"] != nil { out.append(.status("Working…")) }
          if part["toolCall"] != nil { out.append(.status("Searching the web…")) }
        }
      }
      if let g = candidate["groundingMetadata"] as? [String: Any] {
        for q in g["webSearchQueries"] as? [String] ?? [] where !queries.contains(q) { queries.append(q) }
        for chunk in g["groundingChunks"] as? [[String: Any]] ?? [] {
          if let web = chunk["web"] as? [String: Any], let uri = web["uri"] as? String, seen.insert(uri).inserted {
            out.append(.source(.init(url: uri, title: web["title"] as? String)))
          }
        }
      }
      if let r = candidate["finishReason"] as? String { finishReason = r }
    }
    return out
  }

  func finish(queries: [String]? = nil) -> [ISAAssistantEvent] {
    var out: [ISAAssistantEvent] = []
    let queries = queries ?? self.queries
    if !queries.isEmpty { out.append(.searchSuggestions(queries)) }
    switch finishReason {
    case nil, "STOP", "FINISH_REASON_UNSPECIFIED": break
    case "MAX_TOKENS", "CONTINUATION": out.append(.truncated("The answer hit the length limit."))
    case let r?: out.append(.refusal("Gemini stopped the answer (\(r))."))
    }
    return out
  }
}

// MARK: - Google Cloud Vision (reverse image lookup)

struct ISAVisionLookup {
  var entities: [(String, Double)] = []
  var bestGuesses: [String] = []
  var pages: [ISAAssistantSource] = []

  var isEmpty: Bool { entities.isEmpty && bestGuesses.isEmpty && pages.isEmpty }

  /// As text for the model.
  var summary: String {
    var lines: [String] = []
    if !bestGuesses.isEmpty { lines.append("Best guess labels: " + bestGuesses.joined(separator: "; ")) }
    if !entities.isEmpty {
      lines.append("Web entities (score): " + entities.map { String(format: "%@ (%.2f)", $0.0, $0.1) }.joined(separator: "; "))
    }
    if !pages.isEmpty {
      lines.append("Pages with matching images:")
      lines += pages.map { "- \($0.title ?? "") <\($0.url)>" }
    }
    return lines.isEmpty ? "No matches found." : lines.joined(separator: "\n")
  }

  static func run(jpeg: Data, key: String) async throws -> ISAVisionLookup {
    let base = ISAAssistantHTTP.base("vision", "https://vision.googleapis.com")
    let body: [String: Any] = ["requests": [[
      "image": ["content": jpeg.base64EncodedString()],
      "features": [["type": "WEB_DETECTION", "maxResults": 15]],
    ]]]
    let json = try await ISAAssistantHTTP.postJSON(URL(string: base + "/v1/images:annotate")!, body: body,
                                                   headers: ["x-goog-api-key": key])
    let response = ((json as? [String: Any])?["responses"] as? [[String: Any]])?.first ?? [:]
    if let error = response["error"] { throw ISAAssistantError("Image lookup: " + (ISAAssistantHTTP.findMessage(["error": error]) ?? "failed")) }
    return parse(response["webDetection"] as? [String: Any] ?? [:])
  }

  static func parse(_ web: [String: Any]) -> ISAVisionLookup {
    var result = ISAVisionLookup()
    result.entities = (web["webEntities"] as? [[String: Any]] ?? []).compactMap { e in
      guard let d = e["description"] as? String, !d.isEmpty else { return nil }
      return (d, (e["score"] as? NSNumber)?.doubleValue ?? 0)
    }
    result.bestGuesses = (web["bestGuessLabels"] as? [[String: Any]] ?? []).compactMap { $0["label"] as? String }
    result.pages = (web["pagesWithMatchingImages"] as? [[String: Any]] ?? []).prefix(10).compactMap { p in
      guard let url = p["url"] as? String else { return nil }
      let title = (p["pageTitle"] as? String)?.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
      return ISAAssistantSource(url: url, title: title.map(ISASubtitleCat.decodeEntities))
    }
    return result
  }
}

// MARK: - TMDB (title, overview, cast)

struct ISATMDBInfo: Codable {
  var kind: String          // "movie" or "tv"
  var id: Int
  var title: String
  var year: String?
  var overview: String
  var runtimeMinutes: Int?
  var cast: [String]        // "Actor as Character"
  var episodeTitle: String?
  var episodeOverview: String?

  var summary: String {
    var lines = ["TMDB match: \(title)\(year.map { " (\($0))" } ?? "") [\(kind == "tv" ? "TV series" : "film")]"]
    if !overview.isEmpty { lines.append("Overview: \(overview)") }
    if let episodeTitle { lines.append("Episode: \(episodeTitle)" + (episodeOverview.map { " – \($0)" } ?? "")) }
    if let runtimeMinutes { lines.append("Runtime: \(runtimeMinutes) min") }
    if !cast.isEmpty { lines.append("Cast (actor as character): " + cast.joined(separator: "; ")) }
    return lines.joined(separator: "\n")
  }
}

enum ISATMDB {
  static func headersAndQuery(_ key: String) -> ([String: String], String) {
    // A v4 "API Read Access Token" (a long JWT) goes in the header; a v3 API key in the query.
    if key.count > 60 || key.hasPrefix("eyJ") { return (["Authorization": "Bearer \(key)"], "") }
    return ([:], "api_key=" + (key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? key) + "&")
  }

  static func get(_ path: String, _ params: [String: String], key: String) async throws -> [String: Any] {
    let (headers, auth) = headersAndQuery(key)
    let query = params.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }
      .joined(separator: "&")
    let base = ISAAssistantHTTP.base("tmdb", "https://api.themoviedb.org")
    let url = URL(string: "\(base)/3/\(path)?\(auth)\(query)")!
    return try await ISAAssistantHTTP.getJSON(url, headers: headers) as? [String: Any] ?? [:]
  }

  /// Best match for the parsed name; for films the runtime is checked against the file's length.
  static func lookup(_ name: ISAMediaName, duration: Double, key: String) async throws -> ISATMDBInfo? {
    if let season = name.season {
      var params = ["query": name.title, "include_adult": "false"]
      if let y = name.year { params["first_air_date_year"] = y }
      var results = try await get("search/tv", params, key: key)["results"] as? [[String: Any]] ?? []
      if results.isEmpty, name.year != nil {
        params.removeValue(forKey: "first_air_date_year")
        results = try await get("search/tv", params, key: key)["results"] as? [[String: Any]] ?? []
      }
      guard let first = results.first, let id = first["id"] as? Int else { return nil }
      let show = try await get("tv/\(id)", ["append_to_response": "aggregate_credits"], key: key)
      var info = ISATMDBInfo(kind: "tv", id: id, title: show["name"] as? String ?? name.title,
                             year: (show["first_air_date"] as? String).map { String($0.prefix(4)) },
                             overview: show["overview"] as? String ?? "",
                             runtimeMinutes: (show["episode_run_time"] as? [Int])?.first, cast: [])
      if let episode = name.episode {
        if let ep = try? await get("tv/\(id)/season/\(season)/episode/\(episode)", ["append_to_response": "credits"], key: key) {
          info.episodeTitle = ep["name"] as? String
          info.episodeOverview = ep["overview"] as? String
          if let rt = ep["runtime"] as? Int { info.runtimeMinutes = rt }
          let credits = ep["credits"] as? [String: Any] ?? [:]
          let people = (credits["cast"] as? [[String: Any]] ?? []) + (credits["guest_stars"] as? [[String: Any]] ?? [])
          info.cast = castLines(people, limit: 30)
        }
      }
      if info.cast.isEmpty {
        let agg = (show["aggregate_credits"] as? [String: Any])?["cast"] as? [[String: Any]] ?? []
        info.cast = agg.prefix(25).compactMap { p in
          guard let n = p["name"] as? String else { return nil }
          let role = ((p["roles"] as? [[String: Any]])?.first?["character"] as? String) ?? ""
          return role.isEmpty ? n : "\(n) as \(role)"
        }
      }
      return info
    }
    var params = ["query": name.title, "include_adult": "false"]
    if let y = name.year { params["year"] = y }
    var results = try await get("search/movie", params, key: key)["results"] as? [[String: Any]] ?? []
    if results.isEmpty, name.year != nil {
      params.removeValue(forKey: "year")
      results = try await get("search/movie", params, key: key)["results"] as? [[String: Any]] ?? []
    }
    // Check up to three candidates; prefer the one whose runtime matches the file.
    var best: ISATMDBInfo?
    for candidate in results.prefix(3) {
      guard let id = candidate["id"] as? Int else { continue }
      let movie = try await get("movie/\(id)", ["append_to_response": "credits"], key: key)
      let runtime = movie["runtime"] as? Int
      let info = ISATMDBInfo(kind: "movie", id: id, title: movie["title"] as? String ?? name.title,
                             year: (movie["release_date"] as? String).map { String($0.prefix(4)) },
                             overview: movie["overview"] as? String ?? "", runtimeMinutes: runtime,
                             cast: castLines((movie["credits"] as? [String: Any])?["cast"] as? [[String: Any]] ?? [], limit: 30))
      if best == nil { best = info }
      // Only a full-length file can be compared (test clips and partial files are shorter).
      if let runtime, runtime > 0, duration > 600, abs(Double(runtime) * 60 - duration) < max(600, duration * 0.12) {
        return info
      }
    }
    return best
  }

  static func castLines(_ people: [[String: Any]], limit: Int) -> [String] {
    people.prefix(limit).compactMap { p in
      guard let n = p["name"] as? String else { return nil }
      let c = (p["character"] as? String) ?? ""
      return c.isEmpty ? n : "\(n) as \(c)"
    }
  }
}
