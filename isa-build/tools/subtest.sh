#!/bin/zsh
# Subtitle check with Fill screen on, in the real full-screen window.
# Usage: subtest.sh <video> <start-seconds> <out-prefix>
# Opens a separate copy of the built app (never touches a running /Applications copy), presses B
# (Fill screen), pauses on the next subtitle line and captures
# the window to <out-prefix>-paused.png, then plays 2 s and captures <out-prefix>-playing.png.
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
APP="$ROOT/${ISA_DERIVED:-build-test.noindex}/Build/Products/Release/ISA Player.app"
# Never drive a copy that shares the user's settings (bundle id com.isaplayer.app): use the test build.
[[ $(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist" 2>/dev/null) == com.isaplayer.app.test ]] || {
  echo "Not a test build: $APP. Build one with: ISA_DERIVED=build-test.noindex zsh isa-build/build.sh" >&2; exit 2; }
TOOLS=$ROOT/isa-build/tools
VIDEO=$1; START=$2; OUT=$3
[[ -x $ROOT/build.noindex/winid ]] || swiftc -O $TOOLS/winid.swift -o $ROOT/build.noindex/winid
rm -f /tmp/isa.sock
open -n "$APP" --args --mpv-input-ipc-server=/tmp/isa.sock --mpv-mute=yes --mpv-start=$START "$VIDEO"
for i in {1..30}; do [ -S /tmp/isa.sock ] && break; sleep 0.5; done
sleep 4
PID=$(pgrep -f "Release/ISA Player.app/Contents/MacOS" | tail -1)
python3 $TOOLS/ipc.py '["set_property","fullscreen",true]' > /dev/null
sleep 4
WIN=$($ROOT/build.noindex/winid $PID)
python3 $TOOLS/ipc.py '["script-message","isa-ui","bars"]' > /dev/null
sleep 2
# Subtitles start off (ISATrackDefaults): turn the first track on.
python3 $TOOLS/ipc.py '["set_property","sid",1]' > /dev/null
python3 $TOOLS/pause_on_sub.py 60
sleep 1
screencapture -x -o -l $WIN "$OUT-paused.png"
python3 $TOOLS/ipc.py '["set_property","pause",false]' > /dev/null
sleep 2
python3 $TOOLS/ipc.py '["get_property","sub-text"]'
screencapture -x -o -l $WIN "$OUT-playing.png"
sips -Z 700 "$OUT-paused.png" --out "$OUT-paused-s.png" > /dev/null
sips -Z 700 "$OUT-playing.png" --out "$OUT-playing-s.png" > /dev/null
kill $PID
zsh "${0:A:h}/unregister.sh" "$APP"
