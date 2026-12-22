//
//  ISAIconMotion.swift
//  ISA Player
//
//  Moves the icon in the Dock while ISA Player is open (macOS shows a closed app's icon still). One turn of the animation is drawn
//  ahead, a picture at a time with pauses (on the main thread, see ISAAppIcon); after that a step only shows the next finished one. Nothing runs,
//  not even the timer, while a film is in full screen, with Reduce Motion, or with the screen asleep.
//

import Cocoa

final class ISAIconMotion {
  static let shared = ISAIconMotion()
  private static let rate = 15.0, pixels = 256
  /// Seconds for one turn: 8 (slow) to 2 (quick).
  static func seconds(_ speed: Double) -> Double { 8 * pow(0.25, max(0, min(1, speed))) }

  private struct Job: Equatable { let icon: ISAAppIcon; let style: ISAIconStyle }
  private var maker: Timer?
  private var job: Job?
  private var frames: [NSImage] = []
  private var timer: Timer?
  private var started = 0.0
  private var momentEnds = 0.0
  private var momentWaits = false   // for the pictures
  private var asleep = false
  private var inDock = false
  private var redo = false   // the turn waits for the end of full screen to be drawn
  private let tile = NSImageView()
  /// The Settings page's picture, while it is on screen.
  weak var preview: ISAIconPreview? { didSet { wake() } }
  /// Tests: steps shown in the Dock, the longest one, and the slowest picture to draw, in ms.
  private(set) var steps = 0, longest = 0.0, slowest = 0.0

  private init() {
    tile.imageScaling = .scaleProportionallyUpOrDown
    let n = NSWorkspace.shared.notificationCenter
    n.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.asleep = true; self?.wake() }
    n.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.asleep = false; self?.wake() }
    n.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.update() }
  }

  /// A film in full screen, on any screen, has the Mac to itself. The Settings page still moves its picture.
  private var filmFillsScreen: Bool {
    PlayerCore.playerCores.contains { p in p.mainWindow.map { $0.fsState.isFullscreen && $0.isWindowLoaded && $0.window?.isVisible == true } ?? false }
  }
  private var mustRest: Bool { filmFillsScreen && preview?.isOnScreen != true }

  /// A window went into full screen or out of it.
  func fullScreenChanged() {
    guard job != nil || redo || inDock else { return }
    DispatchQueue.main.async { self.wake() }
  }

  /// Call after a change to the icon or its style, and after the launch.
  func update() {
    let icon = ISAAppIcon.current, style = icon.style
    guard !style.moves.isEmpty, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      job = nil
      frames = []
      maker?.invalidate()
      return wake()
    }
    let new = Job(icon: icon, style: style)
    guard new != job else { return wake() }
    if mustRest { redo = true; return wake() }
    let sameTurn = job.map { var a = $0.style; a.always = style.always; return $0.icon == icon && a == style } ?? false
    job = new
    if sameTurn { return wake() }
    let count = Int((ISAIconMotion.seconds(style.speed) * ISAIconMotion.rate).rounded())
    maker?.invalidate()
    guard let art = ISAIconArt(id: icon.id) else { return }
    var out: [NSImage] = []
    // Until it is ready the old turn goes on, if there is one.
    let t = Timer(timeInterval: 0.025, repeats: true) { [weak self] t in
      guard let self, self.job == new else { return t.invalidate() }
      if self.mustRest {
        (self.job, self.redo) = (nil, true)
        return t.invalidate()
      }
      autoreleasepool {
        let began = CACurrentMediaTime()
        if let f = ISAAppIcon.picture(art, style, phase: Double(out.count) / Double(count), pixels: ISAIconMotion.pixels) { out.append(f) } else { t.invalidate() }
        self.slowest = max(self.slowest, (CACurrentMediaTime() - began) * 1000)
      }
      guard out.count == count else { return }
      t.invalidate()
      self.frames = out
      self.started = CACurrentMediaTime()
      if self.momentWaits { self.moment() } else { self.wake() }
    }
    RunLoop.main.add(t, forMode: .common)
    maker = t
  }

  /// The player opened, or a film was started or paused.
  func moment() {
    guard let job else { return }
    momentWaits = frames.isEmpty
    momentEnds = CACurrentMediaTime() + 2 * ISAIconMotion.seconds(job.style.speed)
    if !job.style.always { started = CACurrentMediaTime() }
    wake()
  }

  private var wantsDock: Bool {
    guard !frames.isEmpty, let job, !asleep else { return false }
    return job.style.always || CACurrentMediaTime() < momentEnds
  }

  private func wake() {
    // The Dock keeps its last picture meanwhile; changing it could disturb the move into full screen.
    if mustRest {
      timer?.invalidate()
      timer = nil
      return
    }
    if redo {
      redo = false
      return update()
    }
    let on = !frames.isEmpty && !asleep && (wantsDock || preview?.isOnScreen == true)
    if on, timer == nil {
      let t = Timer(timeInterval: 1 / ISAIconMotion.rate, repeats: true) { [weak self] _ in self?.step() }
      t.tolerance = 0.02
      RunLoop.main.add(t, forMode: .common)
      timer = t
    } else if !on {
      timer?.invalidate()
      timer = nil
      leaveDock()
      preview?.rest()
    }
  }

  private func step() {
    let now = CACurrentMediaTime()
    guard !mustRest, !frames.isEmpty, let job else { return wake() }
    let turn = ISAIconMotion.seconds(job.style.speed), f = frames[Int((now - started) / turn * Double(frames.count)) % frames.count]
    if let preview, preview.isOnScreen { preview.show(f) }
    if wantsDock {
      guard !filmFillsScreen else { return }   // only the Settings page moves
      let dock = NSApp.dockTile
      if !inDock { dock.contentView = tile; inDock = true }
      tile.image = f
      dock.display()
      steps += 1
      longest = max(longest, (CACurrentMediaTime() - now) * 1000)
    } else {
      leaveDock()
      if preview?.isOnScreen != true { wake() }
    }
  }

  private func leaveDock() {
    guard inDock else { return }
    inDock = false
    NSApp.dockTile.contentView = nil
    ISAAppIcon.showInDock()
    NSApp.dockTile.display()
  }

  /// For tests; reading it starts the counts again.
  var report: String {
    defer { steps = 0; longest = 0; slowest = 0; ISAAppIcon.slowest = 0 }
    return "steps \(steps) longest \(String(format: "%.2f", longest)) ms slowest drawing \(String(format: "%.2f", slowest)) ms frames \(frames.count) setting \(String(format: "%.1f", ISAAppIcon.slowest)) ms dock \(inDock)"
  }
}
