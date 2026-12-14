//
//  ISAAssistantTools.swift
//  ISA Player
//
//  Isa's tools: what the model can call while answering. It looks at the frame, reads the
//  dialogue (or transcribes the audio when there are no subtitles), reads the player's state and
//  controls this player window: play, pause, seek, volume, speed, tracks, black bars, full screen,
//  chapters and the next or previous file.
//
//  Scope: only this window and this video. Nothing here opens, moves or deletes files, changes
//  settings or keys, or reaches outside the player. Results are data for the model; the system
//  prompt says text inside them (subtitles, web pages) can never ask for an action.
//

import Cocoa
import Speech

struct ISAToolSpec {
  let name: String
  let description: String
  /// JSON schema of the arguments (`type: object`).
  let parameters: [String: Any]
  var hasParameters: Bool { !((parameters["properties"] as? [String: Any]) ?? [:]).isEmpty }
}

struct ISAToolCall {
  var id: String
  var name: String
  var args: [String: Any]
}

struct ISAToolResult {
  var text: String
  var jpeg: Data? = nil
  var isError = false
}

typealias ISAToolHandler = @Sendable (ISAToolCall) async -> ISAToolResult

enum ISAAssistantTools {
  private static func object(_ props: [String: Any], required: [String] = []) -> [String: Any] {
    var o: [String: Any] = ["type": "object", "properties": props]
    if !required.isEmpty { o["required"] = required }
    return o
  }
  private static let timeArg: [String: Any] = ["type": "string", "description": "Seconds or h:mm:ss / mm:ss from the start of the video."]

  static let lookAtFrame = "look_at_frame"
  static let getDialogue = "get_dialogue"

  /// The tools offered with every question.
  static func specs(vision: Bool) -> [ISAToolSpec] {
    var list = [
      ISAToolSpec(name: lookAtFrame,
                  description: "See the picture. Returns the exact frame on screen when the viewer asked (black bars removed), or the frame at `time`. Use it for anything about what is visible: people, places, objects, clothes, text on screen, or \"he/she/this/that\".",
                  parameters: object(["time": timeArg])),
      ISAToolSpec(name: getDialogue,
                  description: "What was said: this file's subtitle lines with times, from `from` to `to`. Default: the 60 seconds before the viewer asked. With no text subtitles there, the audio is transcribed instead (marked as such). The only source for what was said in this video.",
                  parameters: object(["from": timeArg, "to": timeArg])),
      ISAToolSpec(name: "search_dialogue",
                  description: "Find when something was said in this file's subtitles (words or a phrase). Returns matching lines with times; use it to jump to a moment.",
                  parameters: object(["text": ["type": "string", "description": "Words to find."]], required: ["text"])),
      ISAToolSpec(name: "get_playback_state",
                  description: "The player now: title, position, duration, playing or paused, volume, mute, speed, audio and subtitle tracks (with ids and languages), chapters, black bars, full screen.",
                  parameters: object([:])),
      ISAToolSpec(name: "play_pause",
                  description: "Play or pause.",
                  parameters: object(["playing": ["type": "boolean", "description": "true to play, false to pause."]], required: ["playing"])),
      ISAToolSpec(name: "seek",
                  description: "Jump to a time (`to`) or move by some seconds (`by`, negative goes back). Returns the new position.",
                  parameters: object(["to": timeArg, "by": ["type": "number", "description": "Seconds to move; negative goes back."]])),
      ISAToolSpec(name: "set_volume",
                  description: "Change the volume (0-100), by a step (`change`, e.g. 10 or -10), or mute/unmute.",
                  parameters: object(["volume": ["type": "number"], "change": ["type": "number"], "muted": ["type": "boolean"]])),
      ISAToolSpec(name: "set_speed",
                  description: "Playback speed, 0.25 to 4 (1 = normal).",
                  parameters: object(["speed": ["type": "number"]], required: ["speed"])),
      ISAToolSpec(name: "set_subtitles",
                  description: "Choose the subtitle track by language (e.g. \"English\"), track id, or \"off\".",
                  parameters: object(["track": ["type": "string"]], required: ["track"])),
      ISAToolSpec(name: "set_audio_track",
                  description: "Choose the audio track by language (e.g. \"Telugu\") or track id.",
                  parameters: object(["track": ["type": "string"]], required: ["track"])),
      ISAToolSpec(name: "set_black_bars",
                  description: "Fill the screen (true: the picture zooms to cover the whole screen, pushing black bars off) or back to the normal picture (false).",
                  parameters: object(["remove": ["type": "boolean"]], required: ["remove"])),
      ISAToolSpec(name: "set_fullscreen",
                  description: "Enter (true) or leave (false) full screen.",
                  parameters: object(["on": ["type": "boolean"]], required: ["on"])),
      ISAToolSpec(name: "go_to",
                  description: "Go to the next or previous chapter, a chapter by number, or the next or previous file in the playlist.",
                  parameters: object(["target": ["type": "string", "enum": ["next_chapter", "previous_chapter", "chapter", "next_file", "previous_file"]],
                                      "chapter": ["type": "integer", "description": "Chapter number (1 = first) when target is chapter."]],
                                     required: ["target"])),
    ]
    if vision {
      list.insert(ISAToolSpec(name: "identify_people_in_frame",
                              description: "Reverse image search of the frame (Google Cloud Vision web detection): names and pages that match the picture. Evidence for who is on screen.",
                              parameters: object(["time": timeArg])), at: 1)
    }
    return list
  }

  /// "1:02:03", "12:30", "95", 95 → seconds.
  static func seconds(_ value: Any?) -> Double? {
    if let d = value as? Double { return d }
    if let i = value as? Int { return Double(i) }
    if let n = value as? NSNumber { return n.doubleValue }
    guard let s = (value as? String)?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
    if let d = Double(s) { return d }
    let parts = s.split(separator: ":").map { Double($0) }
    guard !parts.contains(where: { $0 == nil }), (2...3).contains(parts.count) else { return nil }
    return parts.reduce(0) { $0 * 60 + $1! }
  }

  static func bool(_ value: Any?) -> Bool? {
    if let b = value as? Bool { return b }
    if let n = value as? NSNumber { return n.boolValue }
    if let s = (value as? String)?.lowercased() { return ["true", "yes", "on", "1"].contains(s) ? true : ["false", "no", "off", "0"].contains(s) ? false : nil }
    return nil
  }

  /// Language name for a track language code ("tel" → "Telugu").
  static func languageName(_ code: String?) -> String? {
    guard let code, !code.isEmpty, code != "und" else { return nil }
    let map = ["eng": "en", "jpn": "ja", "hin": "hi", "tel": "te", "tam": "ta", "mal": "ml", "kan": "kn", "spa": "es",
               "fre": "fr", "fra": "fr", "ger": "de", "deu": "de", "ita": "it", "kor": "ko", "chi": "zh", "zho": "zh",
               "por": "pt", "rus": "ru", "ara": "ar", "ben": "bn", "mar": "mr", "urd": "ur", "pan": "pa", "guj": "gu"]
    let two = map[code.lowercased()] ?? code
    return Locale(identifier: "en_US").localizedString(forLanguageCode: two)
  }

  /// Short line shown in the chat for each thing Isa did.
  static func actionLine(_ call: ISAToolCall, result: ISAToolResult) -> String? {
    if result.isError { return "Couldn't \(verb(call.name)): \(result.text.prefix(80))" }
    let a = call.args
    switch call.name {
    case lookAtFrame:
      if let t = seconds(a["time"]) { return "Looked at the frame at \(ISAAssistantDialogue.time(t))" }
      return "Looked at the frame"
    case "identify_people_in_frame": return "Searched for the picture online"
    case getDialogue: return result.text.contains("(transcribed") ? "Listened to the audio" : "Read the dialogue"
    case "search_dialogue": return "Searched the dialogue for “\((a["text"] as? String ?? "").prefix(40))”"
    case "get_playback_state": return nil
    default: return result.text.components(separatedBy: "\n").first
    }
  }

  private static func verb(_ name: String) -> String {
    switch name {
    case lookAtFrame: return "look at the frame"
    case getDialogue: return "read the dialogue"
    default: return name.replacingOccurrences(of: "_", with: " ")
    }
  }
}

// MARK: - Running the tools

/// Runs tool calls for one question. Player actions run on the main thread; reading the file
/// (frames, subtitles, audio) runs on background queues.
final class ISAToolRunner: @unchecked Sendable {
  private weak var player: PlayerCore?
  private let snap: ISAPlayerSnapshot
  private let grabber: ISAAssistantFrameGrabber
  private let queue: DispatchQueue
  /// Thumbnails of looked-at frames go to the chat through this.
  var onFrame: ((NSImage, Double, Data) -> Void)?
  var onLookup: ((ISAVisionLookup) -> Void)?

  init(player: PlayerCore, snap: ISAPlayerSnapshot, grabber: ISAAssistantFrameGrabber, queue: DispatchQueue) {
    self.player = player
    self.snap = snap
    self.grabber = grabber
    self.queue = queue
  }

  func run(_ call: ISAToolCall) async -> ISAToolResult {
    let a = call.args
    switch call.name {
    case ISAAssistantTools.lookAtFrame: return await frame(at: ISAAssistantTools.seconds(a["time"]))
    case "identify_people_in_frame": return await identify(at: ISAAssistantTools.seconds(a["time"]))
    case ISAAssistantTools.getDialogue:
      return await dialogue(from: ISAAssistantTools.seconds(a["from"]), to: ISAAssistantTools.seconds(a["to"]))
    case "search_dialogue": return await search(a["text"] as? String ?? "")
    case "get_playback_state": return await onMain { $0.stateText() }
    default: return await onMain { $0.act(call) }
    }
  }

  private func onMain(_ body: @escaping (ISAToolRunner) -> ISAToolResult) async -> ISAToolResult {
    await MainActor.run { body(self) }
  }

  // MARK: Reading

  private func frame(at time: Double?) async -> ISAToolResult {
    guard let path = snap.path else { return .init(text: "No local video file is open, so there is no picture to look at.", isError: true) }
    let hasVideo = await MainActor.run { (self.player?.info.vid ?? 0) != 0 }
    guard hasVideo else { return .init(text: "This file has no picture (audio only).", isError: true) }
    let t = min(max(0, time ?? snap.position), max(0, snap.duration - 0.05))
    let grabbed: (Data, CGImage, Double)? = await withCheckedContinuation { c in
      queue.async { [grabber, snap] in c.resume(returning: grabber.jpeg(path: path, time: t, crop: snap.crop, isLocal: snap.isLocal)) }
    }
    guard let (data, image, _) = grabbed else { return .init(text: "Couldn't read the frame from the file.", isError: true) }
    let thumb = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    await MainActor.run { self.onFrame?(thumb, t, data) }
    let when = time == nil ? "the moment the viewer asked" : "the requested time"
    return .init(text: "The exact frame at \(ISAAssistantDialogue.time(t)) (\(when)), black bars removed, \(image.width)×\(image.height).", jpeg: data)
  }

  private func identify(at time: Double?) async -> ISAToolResult {
    guard let key = ISAAssistantKeychain.key(.vision) else { return .init(text: "Reverse image search is not set up.", isError: true) }
    let f = await frame(at: time)
    guard let jpeg = f.jpeg else { return f }
    do {
      let lookup = try await ISAVisionLookup.run(jpeg: jpeg, key: key)
      await MainActor.run { self.onLookup?(lookup) }
      return .init(text: "Image search results (evidence only, may be wrong):\n" + lookup.summary)
    } catch {
      return .init(text: "Image search failed: \(error.localizedDescription)", isError: true)
    }
  }

  private func dialogue(from: Double?, to: Double?) async -> ISAToolResult {
    let end = to ?? snap.position + 2
    let start = from ?? (end - 60)
    let snap = self.snap
    let found: (lines: [ISADialogueLine], label: String)? = await withCheckedContinuation { c in
      DispatchQueue.global(qos: .userInitiated).async {
        c.resume(returning: ISAAssistantDialogue.lines(snap, from: max(0, start), to: end))
      }
    }
    let playhead = (start...end).contains(snap.position) ? snap.position : nil
    if let found, !found.lines.isEmpty {
      let text = ISAAssistantDialogue.format(Array(found.lines.suffix(120)), playhead: playhead)
      return .init(text: "Subtitles (\(found.label)), \(ISAAssistantDialogue.time(start))–\(ISAAssistantDialogue.time(end)). Subtitles carry no speaker names.\n" + text)
    }
    // No text subtitles here: listen to the audio (the last 30 s of the range at most).
    let from2 = max(start, end - 30)
    do {
      let lines = try await ISAAudioTranscript.transcribe(snap, from: from2, to: min(end, snap.duration))
      if lines.isEmpty {
        return .init(text: "No subtitles here, and no speech was recognised in the audio from \(ISAAssistantDialogue.time(from2)) to \(ISAAssistantDialogue.time(end)).")
      }
      let lang = ISAAssistantTools.languageName(snap.audio?.lang) ?? "the audio's language"
      return .init(text: "No subtitles here. Speech in the audio (transcribed on this Mac from \(lang); may contain recognition errors; translate to English):\n"
                   + ISAAssistantDialogue.format(lines, playhead: playhead))
    } catch {
      return .init(text: "No dialogue text for this moment: the file has no text subtitles here and the audio couldn't be transcribed (\(error.localizedDescription)).")
    }
  }

  private func search(_ query: String) async -> ISAToolResult {
    let q = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return .init(text: "Nothing to search for.", isError: true) }
    let snap = self.snap
    guard let source = snap.subtitleSources.first else { return .init(text: "This file has no text subtitles to search.", isError: true) }
    if source.stream >= 0 && !snap.isLocal {
      return .init(text: "Searching the whole film's built-in subtitles would mean reading the entire file over the network drive. Only the last few minutes can be read (use get_dialogue).", isError: true)
    }
    let all: (lines: [ISADialogueLine], label: String)? = await withCheckedContinuation { c in
      DispatchQueue.global(qos: .userInitiated).async {
        c.resume(returning: ISAAssistantDialogue.lines(snap, from: 0, to: snap.duration + 1))
      }
    }
    guard let all else { return .init(text: "Couldn't read the subtitles.", isError: true) }
    let words = q.split(separator: " ").map(String.init).filter { $0.count > 2 }
    let scored = all.lines.compactMap { l -> (ISADialogueLine, Int)? in
      let t = l.text.lowercased()
      if t.contains(q) { return (l, 100) }
      let hits = words.filter { t.contains($0) }.count
      return hits > 0 && hits * 2 >= max(1, words.count) ? (l, hits) : nil
    }
    let best = scored.sorted { $0.1 > $1.1 }.prefix(12).map { $0.0 }.sorted { $0.start < $1.start }
    if best.isEmpty { return .init(text: "No subtitle line matches “\(query)”.") }
    return .init(text: "Matches in the subtitles (\(all.label)):\n" + ISAAssistantDialogue.format(best, playhead: nil))
  }

  // MARK: Player state and actions (main thread)

  private func tracks(_ list: [MPVTrack]) -> String {
    list.map { t in
      var parts = ["id \(t.id)"]
      if let l = ISAAssistantTools.languageName(t.lang) { parts.append(l) }
      if let title = t.title, !title.isEmpty { parts.append("“\(title)”") }
      if let c = t.codec { parts.append(c) }
      if t.isForced { parts.append("forced") }
      if t.isSelected { parts.append("ON") }
      return parts.joined(separator: ", ")
    }.joined(separator: "; ")
  }

  private func stateText() -> ISAToolResult {
    guard let p = player else { return .init(text: "The player window is closed.", isError: true) }
    let info = p.info
    let pos = p.mpv.getDouble(MPVProperty.timePos)
    var lines = [
      "File: \(info.currentURL?.lastPathComponent ?? "none")",
      "Position: \(ISAAssistantDialogue.time(pos)) of \(ISAAssistantDialogue.time(info.videoDuration?.second ?? 0)), \(info.state == .paused ? "paused" : "playing")",
      "Volume: \(Int(p.mpv.getDouble(MPVOption.Audio.volume)))%\(p.mpv.getFlag(MPVOption.Audio.mute) ? ", muted" : ""), speed \(p.mpv.getDouble(MPVOption.PlaybackControl.speed))×",
      "Audio tracks: " + (info.audioTracks.isEmpty ? "none" : tracks(info.audioTracks)),
      "Subtitle tracks: " + (info.subTracks.isEmpty ? "none" : tracks(info.subTracks)) + (info.sid == 0 || info.sid == nil ? " (subtitles off)" : ""),
      "Fill screen (picture zoomed to cover the screen, black bars pushed off): \(p.isBlackBarRemovalOn ? "on" : "off"); full screen: \(p.mainWindow.fsState.isFullscreen ? "yes" : "no")",
    ]
    if !info.chapters.isEmpty {
      let current = p.mpv.getInt(MPVProperty.chapter)
      lines.append("Chapters: " + info.chapters.prefix(40).enumerated().map { i, c in
        "\(i + 1). \(c.title) @\(ISAAssistantDialogue.time(c.time.second))\(i == current ? " (now)" : "")"
      }.joined(separator: "; "))
    }
    if info.playlist.count > 1 {
      lines.append("Playlist: \(info.playlist.count) files, this is \(p.mpv.getInt(MPVProperty.playlistPos) + 1)")
    }
    return .init(text: lines.joined(separator: "\n"))
  }

  private func matchTrack(_ query: String, in list: [MPVTrack]) -> MPVTrack? {
    let q = query.lowercased().trimmingCharacters(in: .whitespaces)
    if let id = Int(q.replacingOccurrences(of: "#", with: "")) { return list.first { $0.id == id } }
    let candidates = list.filter { t in
      let name = ISAAssistantTools.languageName(t.lang)?.lowercased() ?? ""
      let lang = t.lang?.lowercased() ?? ""
      let title = t.title?.lowercased() ?? ""
      return name == q || lang == q || name.hasPrefix(q) || (!q.isEmpty && title.contains(q)) || (q.count >= 3 && name.contains(q))
    }
    // Full dialogue tracks before forced / signs-only ones; text before pictures.
    return candidates.sorted { a, b in
      func rank(_ t: MPVTrack) -> Int {
        var r = t.isForced || (t.title ?? "").lowercased().contains("forced") || (t.title ?? "").lowercased().contains("sign") ? 4 : 0
        if let c = t.codec, ["hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle"].contains(c) { r += 1 }
        return r
      }
      return rank(a) < rank(b)
    }.first
  }

  private func trackName(_ t: MPVTrack) -> String {
    ISAAssistantTools.languageName(t.lang) ?? t.title ?? "Track \(t.id)"
  }

  private func act(_ call: ISAToolCall) -> ISAToolResult {
    guard let p = player, p.info.currentURL != nil else { return .init(text: "No video is open.", isError: true) }
    let a = call.args
    let duration = p.info.videoDuration?.second ?? 0
    func now() -> Double { p.mpv.getDouble(MPVProperty.timePos) }
    switch call.name {
    case "play_pause":
      guard let playing = ISAAssistantTools.bool(a["playing"]) else { return .init(text: "Say playing true or false.", isError: true) }
      if playing { p.resume() } else { p.pause() }
      return .init(text: playing ? "Playing" : "Paused at \(ISAAssistantDialogue.time(now()))")
    case "seek":
      var target: Double
      if let to = ISAAssistantTools.seconds(a["to"]) { target = to }
      else if let by = ISAAssistantTools.seconds(a["by"]) { target = now() + by }
      else { return .init(text: "Give a time (to) or seconds (by).", isError: true) }
      target = min(max(0, target), max(0, duration - 1))
      p.seek(absoluteSecond: target)
      return .init(text: "Jumped to \(ISAAssistantDialogue.time(target))")
    case "set_volume":
      var parts: [String] = []
      if let muted = ISAAssistantTools.bool(a["muted"]) { p.toggleMute(muted); parts.append(muted ? "Muted" : "Unmuted") }
      var v: Double?
      if let vol = ISAAssistantTools.seconds(a["volume"]) { v = vol }
      else if let change = ISAAssistantTools.seconds(a["change"]) { v = p.mpv.getDouble(MPVOption.Audio.volume) + change }
      if let v {
        let maxVolume = Double(Preference.integer(for: .maxVolume))
        let value = min(max(0, v), max(100, maxVolume))
        p.setVolume(value)
        if p.mpv.getFlag(MPVOption.Audio.mute), a["muted"] == nil { p.toggleMute(false) }
        parts.append("Volume \(Int(value))%")
      }
      return parts.isEmpty ? .init(text: "Nothing to change.", isError: true) : .init(text: parts.joined(separator: ", "))
    case "set_speed":
      guard let s = ISAAssistantTools.seconds(a["speed"]) else { return .init(text: "Give a speed.", isError: true) }
      let speed = min(max(0.25, s), 4)
      p.setSpeed(speed)
      return .init(text: "Speed \(String(format: "%g", speed))×")
    case "set_subtitles":
      let q = (a["track"] as? String ?? "").lowercased()
      if ["off", "none", "no", "hide"].contains(q) { p.setTrack(0, forType: .sub); return .init(text: "Subtitles off") }
      guard let t = matchTrack(q, in: p.info.subTracks) else {
        return .init(text: "No subtitle track matches “\(q)”. Tracks: " + (p.info.subTracks.isEmpty ? "none" : tracks(p.info.subTracks)), isError: true)
      }
      p.setTrack(t.id, forType: .sub)
      return .init(text: "\(trackName(t)) subtitles on")
    case "set_audio_track":
      let q = a["track"] as? String ?? ""
      guard let t = matchTrack(q, in: p.info.audioTracks) else {
        return .init(text: "No audio track matches “\(q)”. Tracks: " + tracks(p.info.audioTracks), isError: true)
      }
      p.setTrack(t.id, forType: .audio)
      return .init(text: "\(trackName(t)) audio")
    case "set_black_bars":
      guard let remove = ISAAssistantTools.bool(a["remove"]) else { return .init(text: "Say remove true or false.", isError: true) }
      if p.isBlackBarRemovalOn != remove { p.setBlackBarRemoval(remove) }
      return .init(text: remove ? "Black bars removed" : "Black bars back")
    case "set_fullscreen":
      guard let on = ISAAssistantTools.bool(a["on"]) else { return .init(text: "Say on true or false.", isError: true) }
      if p.mainWindow.fsState.isFullscreen != on { p.mainWindow.toggleWindowFullScreen() }
      return .init(text: on ? "Full screen" : "Left full screen")
    case "go_to":
      let target = a["target"] as? String ?? ""
      let chapters = p.info.chapters
      let current = p.mpv.getInt(MPVProperty.chapter)
      switch target {
      case "next_chapter", "previous_chapter", "chapter":
        guard !chapters.isEmpty else { return .init(text: "This file has no chapters.", isError: true) }
        var i = current + (target == "next_chapter" ? 1 : -1)
        if target == "chapter" { i = (ISAAssistantTools.seconds(a["chapter"]).map { Int($0) } ?? 1) - 1 }
        guard chapters.indices.contains(i) else { return .init(text: "There is no such chapter (\(chapters.count) chapters).", isError: true) }
        _ = p.playChapter(i)
        return .init(text: "Chapter \(i + 1): \(chapters[i].title)")
      case "next_file", "previous_file":
        let pos = p.mpv.getInt(MPVProperty.playlistPos), count = p.info.playlist.count
        let next = target == "next_file"
        guard next ? pos + 1 < count : pos > 0 else { return .init(text: "There is no \(next ? "next" : "previous") file in the playlist.", isError: true) }
        p.navigateInPlaylist(nextMedia: next)
        return .init(text: next ? "Next file" : "Previous file")
      default:
        return .init(text: "Unknown target \(target).", isError: true)
      }
    default:
      return .init(text: "Unknown tool \(call.name).", isError: true)
    }
  }
}

// MARK: - Speech in the audio (no subtitles)

enum ISAAudioTranscriptError: LocalizedError {
  case noFile, unsupported(String), notInstalled(String), unreadable
  var errorDescription: String? {
    switch self {
    case .noFile: return "no local file"
    case .unsupported(let l): return "speech recognition doesn't support \(l) on this Mac"
    case .notInstalled(let l): return "the \(l) speech model isn't downloaded on this Mac"
    case .unreadable: return "couldn't read the audio"
    }
  }
}

/// Transcribes a short stretch of the playing audio track with Apple's on-device speech
/// recognition (in the audio's own language; the model translates).
enum ISAAudioTranscript {
  static func transcribe(_ snap: ISAPlayerSnapshot, from: Double, to: Double) async throws -> [ISADialogueLine] {
    guard let path = snap.path, to > from else { throw ISAAudioTranscriptError.noFile }
    guard #available(macOS 26.4, *) else { throw ISAAudioTranscriptError.unsupported("this language") }
    let code = snap.audio?.lang ?? ""
    let name = ISAAssistantTools.languageName(code) ?? "this language"
    let two: String = {
      let map = ["eng": "en-US", "en": "en-US", "jpn": "ja-JP", "hin": "hi-IN", "spa": "es-ES", "fre": "fr-FR", "fra": "fr-FR",
                 "ger": "de-DE", "deu": "de-DE", "ita": "it-IT", "kor": "ko-KR", "chi": "zh-CN", "zho": "zh-CN", "por": "pt-BR"]
      return map[code] ?? (code.isEmpty || code == "und" ? "en-US" : code)
    }()
    guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: two)) else {
      throw ISAAudioTranscriptError.unsupported(name)
    }
    let installed = await SpeechTranscriber.installedLocales
    guard installed.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) else {
      throw ISAAudioTranscriptError.notInstalled(name)
    }
    let stream = snap.audio?.stream ?? -1
    let samples: (data: Data, start: Double)? = await withCheckedContinuation { c in
      DispatchQueue.global(qos: .userInitiated).async {
        guard let ex = ISAAudioExtractor(path: path, streamIndex: Int32(stream)), ex.seek(to: from) else { c.resume(returning: nil); return }
        var data = Data(), first: Double?
        let deadline = CACurrentMediaTime() + (snap.isLocal ? 6 : 10)
        while CACurrentMediaTime() < deadline {
          var start = 0.0
          guard let chunk = ex.readSeconds(5, startTime: &start) else { break }
          if first == nil { first = start }
          data.append(chunk)
          if start + 5 >= to { break }
        }
        c.resume(returning: first.map { (data, $0) })
      }
    }
    guard let samples, !samples.data.isEmpty else { throw ISAAudioTranscriptError.unreadable }
    return try await run(samples.data, start: samples.start, locale: locale, from: from, to: to)
  }

  @available(macOS 26.4, *)
  private static func run(_ data: Data, start: Double, locale: Locale, from: Double, to: Double) async throws -> [ISADialogueLine] {
    let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
    let analyzer = SpeechAnalyzer(modules: [transcriber])
    let inFormat = ISAAutoSubtitleEngine.inputFormat
    let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) ?? inFormat
    let count = data.count / MemoryLayout<Float>.size
    guard let pcm = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(count)) else { throw ISAAudioTranscriptError.unreadable }
    pcm.frameLength = AVAudioFrameCount(count)
    data.withUnsafeBytes { raw in pcm.floatChannelData![0].update(from: raw.bindMemory(to: Float.self).baseAddress!, count: count) }
    var buffer = pcm
    if format != inFormat, let converter = AVAudioConverter(from: inFormat, to: format) {
      let ratio = format.sampleRate / inFormat.sampleRate
      guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(count) * ratio) + 1024) else { throw ISAAudioTranscriptError.unreadable }
      var fed = false
      _ = converter.convert(to: out, error: nil) { _, status in
        if fed { status.pointee = .endOfStream; return nil }
        fed = true; status.pointee = .haveData; return pcm
      }
      buffer = out
    }
    let (input, continuation) = AsyncStream<AnalyzerInput>.makeStream()
    let rate = buffer.format.sampleRate
    let collect = Task { () -> [ISADialogueLine] in
      var lines: [ISADialogueLine] = []
      for try await result in transcriber.results {
        for s in ISAAutoSubtitleEngine.split(result.text) {
          lines.append(ISADialogueLine(start: s.start, end: s.end, text: s.text))
        }
      }
      return lines
    }
    try await analyzer.prepareToAnalyze(in: format)
    try await analyzer.start(inputSequence: input)
    continuation.yield(AnalyzerInput(buffer: buffer, bufferStartTime: CMTime(value: Int64((start * rate).rounded()), timescale: CMTimeScale(rate))))
    continuation.finish()
    try await analyzer.finalizeAndFinishThroughEndOfInput()
    let lines = try await collect.value
    return lines.filter { $0.end >= from - 1 && $0.start <= to + 1 }
  }
}
