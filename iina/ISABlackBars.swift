//
//  ISABlackBars.swift
//  ISA Player
//
//  "Remove black bars": crops the black bars baked into the video and zooms the picture so it
//  fills whichever screen the window is on.
//
//  Both steps happen at render time through mpv properties, so hardware decoding stays on:
//  - `video-crop` cuts away the bars found by `ISABlackBarDetector`.
//  - `panscan` (0...1) zooms the cropped picture until it covers the window. mpv computes this
//    against the current window size, so it adapts on its own to a laptop or external display
//    and when the window moves between them.
//

import Cocoa

extension Preference.Key {
  /// Turn black bar removal on for every file as soon as it loads.
  static let isaAutoRemoveBlackBars = Preference.Key("isaAutoRemoveBlackBars")
  /// Only crop the baked-in bars and keep the whole picture (no zoom to fill the screen).
  static let isaBlackBarsKeepWholePicture = Preference.Key("isaBlackBarsKeepWholePicture")
}

/// Black bar state for one player window.
final class ISABlackBarState {
  /// The user wants bars removed. Stays on for the next files in the playlist until turned off.
  var enabled = false
  /// Bumped on every change so a slow detection for an old request is ignored.
  var generation = 0
  /// Detection results per file path; `nil` value means "detected, no usable result".
  var cache: [String: ISABlackBarResult?] = [:]
}

private let detectionQueue = DispatchQueue(label: "com.isaplayer.blackbars", qos: .userInitiated)

extension PlayerCore {

  var isBlackBarRemovalOn: Bool { info.isaBlackBars.enabled }

  func toggleBlackBars() {
    setBlackBarRemoval(!info.isaBlackBars.enabled)
  }

  func setBlackBarRemoval(_ enabled: Bool, showOSD: Bool = true) {
    let state = info.isaBlackBars
    state.enabled = enabled
    state.generation += 1
    if enabled {
      applyBlackBarRemoval(showOSD: showOSD)
    } else {
      resetBlackBarCrop()
      if showOSD { sendOSD(.custom("Black bars: Off")) }
    }
    mainWindow.isaUpdateBlackBarsButton()
  }

  /// Called when a new file has loaded.
  func isaBlackBarsFileLoaded() {
    isaTuneVideoSync()
    isaApplyBlackBarsOnLoad()
  }

  /// Pick the frame timing mode that measured smoothest for this file's frame rate.
  ///
  /// High frame rate video (50/60 fps) is timed to the display refresh (`display-resample`), which
  /// removes the periodic dropped frame when a 60 fps video meets a display running at nearly but
  /// not exactly 60 Hz. Film rates (24/25/30 fps) stay on the audio clock, which measured smoother
  /// for them, notably while the window animates into full screen.
  private func isaTuneVideoSync() {
    let fps = mpv.getDouble(MPVProperty.containerFps)
    let mode = fps > 40 ? "display-resample" : "audio"
    _ = mpv.setString(MPVOption.VideoSync.videoSync, mode)
    log("ISA Player: video-sync=\(mode) for \(fps) fps")
  }

  private func isaApplyBlackBarsOnLoad() {
    let state = info.isaBlackBars
    // Never carry a crop over from the previous file (or a watch-later resume).
    resetBlackBarCrop()
    if !state.enabled && Preference.bool(for: .isaAutoRemoveBlackBars) {
      state.enabled = true
    }
    if state.enabled {
      state.generation += 1
      applyBlackBarRemoval(showOSD: false)
    }
    mainWindow.isaUpdateBlackBarsButton()
  }

  /// Re-apply with the current settings, e.g. after "Keep whole picture" changed.
  func isaReapplyBlackBars() {
    guard info.isaBlackBars.enabled else { return }
    info.isaBlackBars.generation += 1
    applyBlackBarRemoval(showOSD: true)
  }

  /// "A" key (script-message isa-cycle-audio): next audio track, wrapping around, never "off"
  /// (mpv's own `cycle audio` includes off). The usual track OSD shows the new track.
  func isaCycleAudio() {
    let tracks = info.audioTracks.sorted { $0.id < $1.id }
    guard !tracks.isEmpty else { sendOSD(.custom("No audio tracks")); return }
    let i = tracks.firstIndex { $0.id == info.aid } ?? -1
    setTrack(tracks[(i + 1) % tracks.count].id, forType: .audio)
  }

  /// "V" key (script-message isa-cycle-sub): next subtitle track, then off, then the first again.
  /// Makes subtitles visible (an earlier V / Ctrl+V may have hidden them) and redraws the paused
  /// frame, so the new track's line appears at once instead of after pressing play.
  func isaCycleSubtitles() {
    let tracks = info.subTracks.sorted { $0.id < $1.id }
    guard !tracks.isEmpty else { sendOSD(.custom("No subtitle tracks")); return }
    let i = tracks.firstIndex { $0.id == info.sid } ?? -1
    let next = i + 1 < tracks.count ? tracks[i + 1].id : 0     // 0 = off
    if next != 0 && !mpv.getFlag(MPVOption.Subtitles.subVisibility) {
      mpv.setFlag(MPVOption.Subtitles.subVisibility, true)
    }
    setTrack(next, forType: .sub)
    isaRedrawBlendedSubtitles()
  }

  /// Used by the Subtitle Style panel so style changes show at once while paused.
  func isaRedrawSubtitlesIfPaused() { isaRedrawBlendedSubtitles() }

  private func resetBlackBarCrop() {
    _ = mpv.setString(MPVOption.Video.videoCrop, "")
    mpv.setDouble(MPVOption.Video.panscan, 0)
    isaRedrawBlendedSubtitles()
  }

  /// Subtitles are blended into the video frame (see MPVController). While paused, mpv reuses the
  /// frame with the subtitle it already drew for the old crop/zoom, which is now out of view.
  /// A zero-length exact seek re-decodes the current frame and draws the subtitle again for the new
  /// crop/zoom straight away (during playback every new frame does this by itself).
  private func isaRedrawBlendedSubtitles() {
    guard info.state.active, mpv.getFlag(MPVOption.PlaybackControl.pause) else { return }
    _ = mpv.command(rawString: "seek 0 relative+exact")
  }

  private func applyBlackBarRemoval(showOSD: Bool) {
    let state = info.isaBlackBars
    guard let url = info.currentURL else { return }

    // Streams can't be scanned without downloading them: just fill the screen.
    guard url.isFileURL, !info.isNetworkResource else {
      applyBlackBarResult(nil, showOSD: showOSD)
      return
    }

    let path = url.path
    if let cached = state.cache[path] {
      applyBlackBarResult(cached, showOSD: showOSD)
      return
    }

    let generation = state.generation
    if showOSD { sendOSD(.custom("Finding black bars…")) }
    detectionQueue.async { [weak self] in
      let started = Date()
      let result = ISABlackBarDetector.detect(inFile: path, samples: 9)
      let elapsed = String(format: "%.2f", Date().timeIntervalSince(started))
      DispatchQueue.main.async {
        guard let self else { return }
        self.log("Black bar detection for \(url.lastPathComponent) took \(elapsed)s: \(result?.description ?? "no result")")
        state.cache.updateValue(result, forKey: path)
        guard state.generation == generation, state.enabled, self.info.currentURL?.path == path else { return }
        self.applyBlackBarResult(result, showOSD: showOSD)
      }
    }
  }

  private func applyBlackBarResult(_ result: ISABlackBarResult?, showOSD: Bool) {
    let keepWholePicture = Preference.bool(for: .isaBlackBarsKeepWholePicture)
    let message: String
    if let result, result.hasBars {
      _ = mpv.setString(MPVOption.Video.videoCrop, "\(result.width)x\(result.height)+\(result.x)+\(result.y)")
      message = keepWholePicture ? "Black bars removed" : "Black bars removed · Filling screen"
    } else {
      _ = mpv.setString(MPVOption.Video.videoCrop, "")
      message = keepWholePicture ? "No black bars in this video" : "Filling screen"
    }
    mpv.setDouble(MPVOption.Video.panscan, keepWholePicture ? 0 : 1)
    isaRedrawBlendedSubtitles()
    if showOSD { sendOSD(.custom(message)) }
  }
}

// MARK: - Control bar buttons

extension MainWindowController {

  func isaUpdateBlackBarsButton() {
    isaControlBar?.refresh()
    let type = Preference.ToolBarButton.blackBars
    guard let button = oscToolbarView.subviews.compactMap({ $0 as? NSButton })
      .first(where: { $0.tag == type.rawValue }) else { return }
    button.image = player.isBlackBarRemovalOn ? type.alternateImage() : type.image()
  }

  /// Pop-up menu listing the audio tracks, opened from the control bar's audio button.
  func showAudioChooseMenu(forView view: NSView) {
    let menu = NSMenu()
    menu.autoenablesItems = false
    let tracks = player.info.audioTracks
    if tracks.isEmpty {
      menu.addItem(withTitle: "No audio tracks", enabled: false)
    } else {
      menu.addItem(withTitle: NSLocalizedString("track.none", comment: "<None>"),
                   action: #selector(isaChosenAudioFromMenu(_:)), target: self,
                   stateOn: player.info.aid == 0)
      for track in tracks {
        menu.addItem(withTitle: track.readableTitle,
                     action: #selector(isaChosenAudioFromMenu(_:)), target: self,
                     obj: track, stateOn: track.id == player.info.aid)
      }
    }
    NSMenu.popUpContextMenu(menu, with: NSApp.currentEvent!, for: view)
  }

  @objc func isaChosenAudioFromMenu(_ sender: NSMenuItem) {
    if let track = sender.representedObject as? MPVTrack {
      player.setTrack(track.id, forType: .audio)
    } else {
      player.setTrack(0, forType: .audio)
    }
  }

  /// Adds "Search Subtitles Online…" to the subtitle button's pop-up menu.
  func isaAddOnlineSearch(to menu: NSMenu) {
    menu.addItem(NSMenuItem.separator())
    let item = NSMenuItem(title: "Search Subtitles Online…",
                          action: #selector(isaSearchSubtitlesOnline(_:)), keyEquivalent: "")
    item.target = self
    menu.addItem(item)
    let style = NSMenuItem(title: "Subtitle Style…", action: #selector(isaShowSubtitleStyle(_:)), keyEquivalent: "")
    style.target = self
    menu.addItem(style)
    let cat = NSMenuItem(title: "Get English Subtitles from Subtitlecat",
                         action: #selector(isaSubtitleCat(_:)), keyEquivalent: "")
    cat.target = self
    menu.addItem(cat)
    let generating = player.isaAutoSubtitles.isRunning
    let auto = NSMenuItem(title: generating ? "Stop Generating Subtitles" : "Generate English Subtitles (Apple)",
                          action: #selector(isaToggleAutoSubtitles(_:)), keyEquivalent: "")
    auto.target = self
    menu.addItem(auto)
  }

  @objc func isaShowSubtitleStyle(_ sender: NSMenuItem) {
    ISASubtitleStylePanel.shared.show()
  }

  @objc func isaSubtitleCat(_ sender: NSMenuItem) {
    player.isaSubtitleCat.search()
  }

  @objc func isaToggleAutoSubtitles(_ sender: NSMenuItem) {
    player.isaAutoSubtitles.toggle()
  }

  @objc func isaSearchSubtitlesOnline(_ sender: NSMenuItem) {
    menuActionHandler.menuFindOnlineSub(.dummy)
  }
}

// MARK: - Main menu

/// Handles the ISA Player items added to the Video menu.
final class ISAMenuActions: NSObject, NSMenuItemValidation {
  static let shared = ISAMenuActions()

  static let removeBlackBarsItem: NSMenuItem = {
    let item = NSMenuItem(title: "Remove Black Bars", action: #selector(toggleBlackBars(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  static let keepWholePictureItem: NSMenuItem = {
    let item = NSMenuItem(title: "Keep Whole Picture (Don't Zoom to Fill)",
                          action: #selector(toggleKeepWholePicture(_:)), keyEquivalent: "")
    item.target = shared
    item.indentationLevel = 1
    return item
  }()

  static let autoItem: NSMenuItem = {
    let item = NSMenuItem(title: "Remove Black Bars Automatically",
                          action: #selector(toggleAuto(_:)), keyEquivalent: "")
    item.target = shared
    item.indentationLevel = 1
    return item
  }()

  /// Insert the items into the Video menu, right after the Crop submenu.
  static func install(in videoMenu: NSMenu, after cropMenu: NSMenu) {
    let cropIndex = videoMenu.items.firstIndex { $0.submenu === cropMenu } ?? (videoMenu.items.count - 1)
    var index = cropIndex + 1
    for item in [NSMenuItem.separator(), removeBlackBarsItem, keepWholePictureItem, autoItem, NSMenuItem.separator()] {
      videoMenu.insertItem(item, at: index)
      index += 1
    }
  }

  static func updateStates() {
    removeBlackBarsItem.state = PlayerCore.active.isBlackBarRemovalOn ? .on : .off
    keepWholePictureItem.state = Preference.bool(for: .isaBlackBarsKeepWholePicture) ? .on : .off
    autoItem.state = Preference.bool(for: .isaAutoRemoveBlackBars) ? .on : .off
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem === ISAMenuActions.removeBlackBarsItem {
      return PlayerCore.active.info.state.active
    }
    return true
  }

  @objc func toggleBlackBars(_ sender: NSMenuItem) {
    PlayerCore.active.toggleBlackBars()
  }

  @objc func toggleKeepWholePicture(_ sender: NSMenuItem) {
    Preference.set(!Preference.bool(for: .isaBlackBarsKeepWholePicture), for: .isaBlackBarsKeepWholePicture)
    PlayerCore.active.isaReapplyBlackBars()
  }

  @objc func toggleAuto(_ sender: NSMenuItem) {
    let newValue = !Preference.bool(for: .isaAutoRemoveBlackBars)
    Preference.set(newValue, for: .isaAutoRemoveBlackBars)
    if newValue, !PlayerCore.active.isBlackBarRemovalOn, PlayerCore.active.info.state.active {
      PlayerCore.active.setBlackBarRemoval(true)
    }
  }
}
