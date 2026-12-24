// Tests of the favorite scenes' files (ISASceneStore.swift alone, no player):
//   swiftc -o /tmp/scenestore ISAPlayer/ISASceneStore.swift isa-build/tools/scenestore/main.swift && /tmp/scenestore
// Works in a folder of its own under the temporary directory.
import Foundation

let root = FileManager.default.temporaryDirectory.appendingPathComponent("scenestore-\(UUID().uuidString)")
let films = root.appendingPathComponent("films"), moved = root.appendingPathComponent("moved")
for d in [films, moved] { try! FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
let store = ISASceneStore.shared
store.folder = root.appendingPathComponent("favorite_scenes")
store.defaults = UserDefaults(suiteName: "scenestore-test-\(UUID().uuidString)")!
store.retryDelay = 0.05

var passed = 0, failed = 0
func check(_ what: String, _ ok: Bool) { if ok { passed += 1 } else { failed += 1 }; print(ok ? "PASS" : "FAIL", what) }
func turn(_ seconds: Double = 0.15) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)); store.flush(); RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }

func film(_ name: String, _ bytes: Int, in dir: URL = films) -> URL {
  let u = dir.appendingPathComponent(name)
  try! Data(count: bytes).write(to: u)
  return u
}
final class Holder { var list: ISASceneList!; var calls = 0 }
func open(_ u: URL, _ duration: Double = 2600, wait: Bool = true) -> Holder {
  let h = Holder()
  store.open(u, duration: duration) { h.list = $0; h.calls += 1 }
  if wait { turn() }
  return h
}
func json(_ name: String) -> URL { store.folder.appendingPathComponent(name + ".json") }
func saved() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: store.folder.path)) ?? []).sorted() }

// Marks, saving, opening again
let e6 = film("Suits.S04E06.mkv", 1000), e7 = film("Suits.S04E07.mkv", 1001)
var a: Holder! = open(e6)
check("opening a video writes nothing", saved().isEmpty)
a.list.start(at: 100); check("start is open", a.list.openStart == 100)
check("too short stays open", a.list.end(at: 100.2) == nil && a.list.openStart == 100)
check("end saves", a.list.end(at: 150)?.end == 150 && a.list.openStart == nil)
a.list.start(at: 300); let swapped = a.list.end(at: 250)
check("end before start is swapped", swapped?.start == 250 && swapped?.end == 300)
check("last 60 s", a.list.mark(last: 60, before: 754.2)?.start == 694.2)
check("last 60 s near the beginning", { let s = a.list.mark(last: 60, before: 20); let ok = s?.start == 0 && s?.end == 20; a.list.delete(s!.id); return ok }())
check("the same stretch twice is one scene", a.list.mark(last: 60, before: 754.6)?.start == 694.2 && a.list.scenes.count == 3)
turn()
let three = a.list.scenes
a = nil; a = open(e6)
check("three scenes come back", a.list.scenes == three && three.count == 3)
a.list.start(at: 900); _ = a.list.end(at: 950); turn()
check("a fourth leaves the first three alone", Array(a.list.scenes.prefix(3)) == three && a.list.scenes.count == 4)
a.list.start(at: 1200); turn(); a = nil; a = open(e6)
check("unfinished scene comes back", a.list.openStart == 1200)
check("ended later", a.list.end(at: 1210) != nil)

// Two videos
let b = open(e7)
check("another episode is empty, nothing offered", b.list.scenes.isEmpty && b.list.suggestion == nil)

// Editing
let id = a.list.scenes[0].id
a.list.rename(id, "  Harvey & Louis  "); a.list.setStart(id, 90); a.list.setEnd(id, 5000)
check("rename, start, end within the video", a.list.scene(id).map { a.list.title(of: $0) == "Harvey & Louis" && $0.start == 90 && $0.end == 2600 } ?? false)
a.list.setEnd(id, 0); check("end stays behind the start", a.list.scene(id)?.end == 90.5)
a.list.setEnd(id, 150)
let before = a.list.scenes
a.list.delete(before[1].id); a.list.delete(before[2].id); turn()
let onDisk = try! JSONDecoder().decode(ISASceneFile.self, from: Data(contentsOf: json("Suits.S04E06.mkv-1000")))
check("deleted on the disk too", onDisk.scenes.count == before.count - 2)
a.list.undoDelete(); a.list.undoDelete()
check("undo brings both back", a.list.scenes == before && a.list.deleted.isEmpty)
turn()
check("openStart is written as null", (try! String(contentsOf: json("Suits.S04E06.mkv-1000"), encoding: .utf8)).contains("\"openStart\" : null"))
check("next and previous", a.list.next(after: 100)?.id == before[1].id && a.list.previous(before: before[2].start + 1)?.id == before[1].id)

// Two windows
let second = open(e6)
check("two windows share a list", second.list === a.list)
second.list.start(at: 2000); _ = second.list.end(at: 2010); a.list.start(at: 2100); _ = a.list.end(at: 2110); turn()
check("marks of both are saved", try! JSONDecoder().decode(ISASceneFile.self, from: Data(contentsOf: json("Suits.S04E06.mkv-1000"))).scenes.count == before.count + 2)

// Moved, renamed, replaced
let all = a.list.scenes
second.list = nil; a = nil
let elsewhere = moved.appendingPathComponent("Suits.S04E06.mkv")
try! FileManager.default.moveItem(at: e6, to: elsewhere)
a = open(elsewhere)
check("moved file keeps its scenes", a.list.scenes == all)
turn(); a = nil
let renamed = moved.appendingPathComponent("New name.mkv")
try! FileManager.default.moveItem(at: elsewhere, to: renamed)
a = open(renamed, 2600.8)
check("renamed: offered, not taken", a.list.scenes.isEmpty && a.list.suggestion?.scenes.count == all.count)
a.list.start(at: 10); _ = a.list.end(at: 15); a.list.acceptSuggestion(); turn()
check("accepted next to a new mark", a.list.scenes.count == all.count + 1 && saved().contains("New name.mkv-1000.json"))
let replaced = open(film("Suits.S04E06.mkv", 1234), 2500)
check("replaced: offered", replaced.list.suggestion?.scenes.count == all.count)
replaced.list.declineSuggestion(); replaced.list = nil
check("declined is remembered", open(films.appendingPathComponent("Suits.S04E06.mkv"), 2500).list.suggestion == nil)
check("same size, other length and name: nothing offered", open(film("Other.mkv", 1001), 90).list.suggestion == nil)

// Size not known yet
var known: Int64? = nil
let read = store.sizeOf
store.sizeOf = { _ in known }
let slow = film("Slow.mkv", 4242)
var c: Holder! = open(slow)
c.list.start(at: 5); _ = c.list.end(at: 9)
c = nil   // the window is closed before the size is known
turn(0.3)
check("nothing saved under size 0", !saved().contains { $0.hasSuffix("-0.json") } && !saved().contains { $0.hasPrefix("Slow") })
known = 4242; turn(0.6)
check("saved once the size is known, also after closing", saved().contains("Slow.mkv-4242.json"))
known = nil
let late = open(slow); late.list.start(at: 20); _ = late.list.end(at: 30); known = 4242; turn(0.6)
check("marks made meanwhile join the saved ones", late.list.scenes.map(\.start) == [5, 20])
store.sizeOf = read

// Damaged files
func damage(_ text: String, _ name: String, _ bytes: Int) -> Holder { try! Data(text.utf8).write(to: json("\(name)-\(bytes)")); return open(film(name, bytes)) }
let d1 = damage("{ not json", "D1.mkv", 501)
check("damaged: a copy is kept, the user is told", d1.list.scenes.isEmpty && d1.list.problem == .damaged && saved().contains { $0.hasPrefix("D1.mkv-501.json.damaged-") })
check("damaged: nothing empty is written", !saved().contains("D1.mkv-501.json"))
_ = d1.list.mark(last: 10, before: 50); turn(); d1.list = nil
check("damaged: new marks are saved, one copy only", open(films.appendingPathComponent("D1.mkv")).list.scenes.count == 1 && saved().filter { $0.hasPrefix("D1") }.count == 2)
let good = #"{"id":"x","start":1,"end":5,"title":"ok","createdAt":"","updatedAt":""}"#
let d2 = damage(#"{"version":1,"file":{},"scenes":[\#(good),{"id":"y","start":"?"}],"openStart":7}"#, "D2.mkv", 502)
check("partly damaged: what is sound is saved", d2.list.scenes.map(\.id) == ["x"] && d2.list.openStart == 7 && saved().contains("D2.mkv-502.json"))

// Names
let long = ISASceneVideo(name: String(repeating: "తెలుగు", count: 14) + ".mkv", size: 99), long2 = ISASceneVideo(name: String(repeating: "తెలుగు", count: 14) + "2.mkv", size: 99)
check("very long names fit and differ", long.key.utf8.count < 230 && long.key != long2.key)
check("both spellings of an accent are one name", ISASceneVideo(name: "Ame\u{301}lie.mkv", size: 1).key == ISASceneVideo(name: "Am\u{e9}lie.mkv", size: 1).key)

try? FileManager.default.removeItem(at: root)
print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
