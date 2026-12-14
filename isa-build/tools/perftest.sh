#!/bin/zsh
# Usage: perftest.sh <video> [seconds] [extra --mpv-... options]
# Launches the built ISA Player, enters full screen, reports frame drops and shader errors.
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
APP="$ROOT/${ISA_DERIVED:-build-test.noindex}/Build/Products/Release/ISA Player.app"
# Never drive a copy that shares the user's settings (bundle id com.isaplayer.app): use the test build.
[[ $(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist" 2>/dev/null) == com.isaplayer.app.test ]] || {
  echo "Not a test build: $APP. Build one with: ISA_DERIVED=build-test.noindex zsh isa-build/build.sh" >&2; exit 2; }
IPC="$ROOT/isa-build/tools/ipc.py"
VIDEO="$1"; SECS=${2:-20}
pkill -f "Release/ISA Player.app/Contents/MacOS"; sleep 1
rm -f /tmp/isa.sock /tmp/isa-mpv.log
open -n "$APP" --args --mpv-input-ipc-server=/tmp/isa.sock --mpv-log-file=/tmp/isa-mpv.log --mpv-mute=yes "${@:3}" "$VIDEO"
for i in {1..20}; do [ -S /tmp/isa.sock ] && break; sleep 0.5; done
sleep 3
get() { python3 $IPC "[\"get_property\",\"$1\"]" | sed -n "s/.*'data': \([^,}]*\).*/\1/p"; }
python3 $IPC '["set_property","fullscreen",true]' > /dev/null
sleep 6
echo "drops after entering full screen: $(get frame-drop-count)"
a=$(get frame-drop-count); sleep $SECS; b=$(get frame-drop-count)
echo "drops during ${SECS}s steady playback: $((b - a))"
echo "decoder drops: $(get decoder-frame-drop-count)  delayed: $(get vo-delayed-frame-count)  hwdec: $(get hwdec-current)  fps: $(get container-fps)"
echo "shader compile errors: $(grep -c 'Failed compiling' /tmp/isa-mpv.log)"
pkill -f "Release/ISA Player.app/Contents/MacOS"
zsh "${0:A:h}/unregister.sh" "$APP"
