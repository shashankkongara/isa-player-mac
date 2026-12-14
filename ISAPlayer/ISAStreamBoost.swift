//
//  ISAStreamBoost.swift
//  ISA Player
//
//  Faster playback of big films on a network drive (ISA Mount: Google Drive over FUSE-T/NFS).
//
//  1. A much bigger read-ahead buffer for files on a network volume (2 GiB ahead, 512 MiB kept
//     behind), so a few minutes of film are always on hand: a slow moment on the network no longer
//     reaches the picture, and short jumps back are instant.
//  2. After a stall, playback waits for 2 s of film instead of 1 s, so it doesn't stall again a
//     moment later.
//  3. Prefetch: mpv reads the file one piece after another, so each piece waits its turn on the
//     network. Right after opening or a seek (and whenever the buffer runs low) this asks ISA Mount
//     for the next pieces in parallel, a little ahead of where mpv reads. ISA Mount keeps them, so
//     mpv's own reads are then answered from the Mac instead of the internet.
//
//  Local files are left exactly as before. `defaults write <bundle id> isaStreamBoost -bool NO`
//  turns all of it off.
//

import Foundation

final class ISAStreamBoost {
  private unowned let player: PlayerCore
  private let queue = DispatchQueue(label: "com.isaplayer.streamboost", qos: .userInitiated)
  private let fetchQueue = DispatchQueue(label: "com.isaplayer.streamboost.fetch", qos: .userInitiated,
                                         attributes: .concurrent)

  static var enabled: Bool { UserDefaults.standard.object(forKey: "isaStreamBoost") as? Bool ?? true }

  /// Size of one prefetch read; ISA Mount works in 4 MB blocks.
  private let chunk: Int64 = 4 << 20
  /// How far ahead of mpv's read position to keep fetched.
  private let window: Int64 = 384 << 20
  /// Reads in flight at once.
  private let parallel = 6

  private var session = 0
  /// The normal settings, to put back for a local file.
  private var saved: (ahead: String, behind: String, wait: String, initial: Bool)?
  private var handle: FileHandle?
  private var size: Int64 = 0
  private var fetched = IndexSet()      // chunk numbers already asked for
  private var inFlight = 0
  private var timer: DispatchSourceTimer?
  private var lastPos: Int64 = -1

  init(player: PlayerCore) {
    self.player = player
  }

  // MARK: Player hooks (main thread)

  func fileLoaded() {
    close()
    guard ISAStreamBoost.enabled, let url = player.info.currentURL, url.isFileURL else { return }
    let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey, .fileSizeKey])
    let mpv = player.mpv!
    guard values?.volumeIsLocal == false else {
      // A local file after a network one in the same window: back to the normal settings.
      if let saved {
        _ = mpv.setString(MPVOption.Demuxer.demuxerMaxBytes, saved.ahead)
        _ = mpv.setString(MPVOption.Demuxer.demuxerMaxBackBytes, saved.behind)
        _ = mpv.setString(MPVOption.Cache.cachePauseWait, saved.wait)
        mpv.setFlag(MPVOption.Cache.cachePauseInitial, saved.initial)
        self.saved = nil
      }
      return
    }
    if saved == nil {
      saved = (mpv.getString(MPVOption.Demuxer.demuxerMaxBytes) ?? "150MiB",
               mpv.getString(MPVOption.Demuxer.demuxerMaxBackBytes) ?? "50MiB",
               mpv.getString(MPVOption.Cache.cachePauseWait) ?? "1",
               mpv.getFlag(MPVOption.Cache.cachePauseInitial))
    }
    _ = mpv.setString(MPVOption.Demuxer.demuxerMaxBytes, "2GiB")
    _ = mpv.setString(MPVOption.Demuxer.demuxerMaxBackBytes, "512MiB")
    _ = mpv.setString(MPVOption.Cache.cachePauseWait, "2")
    // After opening or a seek, hold the first picture until ~2 s are buffered, then play on
    // without a hiccup (instead of playing half a second, freezing, and starting again).
    mpv.setFlag(MPVOption.Cache.cachePauseInitial, true)
    player.log("Stream boost on for network file: 2 GiB ahead, 512 MiB behind, 2 s start buffer, prefetch")

    guard let fh = try? FileHandle(forReadingFrom: url) else { return }
    session += 1
    let s = session
    let fileSize = Int64(values?.fileSize ?? 0)
    queue.async { [self] in
      handle = fh
      size = fileSize
      fetched = IndexSet()
      inFlight = 0
      lastPos = -1
      let t = DispatchSource.makeTimerSource(queue: queue)
      t.schedule(deadline: .now() + 0.1, repeating: 0.1)
      t.setEventHandler { [weak self] in self?.tick(s) }
      timer = t
      t.resume()
    }
  }

  func close() {
    session += 1
    queue.async { [self] in
      timer?.cancel()
      timer = nil
      try? handle?.close()
      handle = nil
      fetched = IndexSet()
    }
  }

  // MARK: Prefetch (own queue)

  private func tick(_ s: Int) {
    guard s == session, handle != nil else { return }
    // mpv must not be asked anything once it is shutting down (a quit sent straight to mpv, e.g.
    // over IPC, skips stop(); reading a property then crashed).
    let state = player.info.state
    guard state != .shuttingDown, state != .shutDown else { return }
    // mpv's API may be called from any thread.
    let mpv = player.mpv!
    let pos = Int64(mpv.getInt("stream-pos"))
    guard pos > 0 else { return }
    let ahead = mpv.getDouble("demuxer-cache-duration")
    let idle = mpv.getFlag("demuxer-cache-idle")
    let jumped = lastPos < 0 || pos < lastPos - chunk || pos > lastPos + 64 * chunk
    lastPos = pos
    if jumped {
      // A seek: what was fetched elsewhere no longer helps the count.
      fetched = IndexSet()
    }
    // Only when it helps: right after a jump, or while the buffer is short. Once mpv has minutes
    // in hand and is idle, leave the network alone (seek previews use it then).
    guard jumped || (!idle && ahead < 60) else { return }

    let first = Int(pos / chunk) + 1   // mpv is reading the current one itself
    let last = Int(min(size - 1, pos + window) / chunk)
    guard first <= last else { return }
    for index in first...last {
      if inFlight >= parallel { break }
      if fetched.contains(index) { continue }
      fetched.insert(index)
      inFlight += 1
      let offset = Int64(index) * chunk
      // Each read gets its own copy of the file descriptor, taken here on `queue` where close()
      // also runs: a read still in flight when the file changes keeps working on its copy.
      // (Reading the FileHandle's descriptor after close() threw an Objective-C exception that
      // quit the player when the next ISA Mount film opened in the same window.)
      let fd = dup(handle!.fileDescriptor)
      guard fd >= 0 else { inFlight -= 1; continue }
      let count = Int(chunk)
      fetchQueue.async { [weak self] in
        // A plain read through the mount; the data itself isn't needed here.
        _ = ISAStreamBoost.read(fd, at: offset, count: count)
        Darwin.close(fd)
        self?.queue.async { self?.inFlight -= 1 }
      }
    }
  }

  private static func read(_ fd: Int32, at offset: Int64, count: Int) -> Int {
    var buffer = [UInt8](repeating: 0, count: count)
    let n = buffer.withUnsafeMutableBytes { pread(fd, $0.baseAddress, count, off_t(offset)) }
    return n
  }
}
