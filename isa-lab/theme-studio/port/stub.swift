enum Preference { enum ToolBarButton: Int { case audioTrack, subTrack, blackBars, fullScreen, settings } }
import Cocoa
@_silgen_name("objc_setExceptionPreprocessor") func setPre(_ f: @convention(c) (AnyObject) -> AnyObject) -> UnsafeRawPointer?
func watchExceptions() { _ = setPre { e in FileHandle.standardError.write("EXC \((e as? NSException)?.reason ?? "?")\n\(Thread.callStackSymbols.prefix(9).joined(separator: "\n"))\n".data(using: .utf8)!); return e } }
