#!/bin/zsh
# Start the test copy (build-test.noindex, bundle id com.isaplayer.app.test) muted and in the background, as a second instance next to
# any open ISA Player (never takes focus, never stops the user's player):
#   zsh isa-build/tools/uitest.sh <video> [extra --mpv-... options]
# then drive it with: python3 isa-build/tools/ipc.py /tmp/isat.sock '["script-message","isa-ui","hover","0.4"]'
# capture its window with: zsh isa-build/tools/uitest.sh --shot out.png ; stop it with --quit.
# Test hooks (script-message isa-ui ...): winid <file>, show, hide, hover|press|release <fraction>,
# bars, panel audio|subs|speed|settings|close, probe <file>|off, knobtrace <file> <seconds>,
# occlusion <file>, fullscreen.
# ISA_DERIVED=build-test.noindex: use that build folder instead (see build.sh).
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
D=${ISA_DERIVED:-build-test.noindex}
APP="$ROOT/$D/Build/Products/Release/ISA Player.app"
# Never drive a copy that shares the user's settings (bundle id com.isaplayer.app): use the test build.
[[ $(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist" 2>/dev/null) == com.isaplayer.app.test ]] || {
  echo "Not a test build: $APP. Build one with: ISA_DERIVED=build-test.noindex zsh isa-build/build.sh" >&2; exit 2; }
BIN="$D/Build/Products/Release/ISA Player.app/Contents/MacOS"
if [[ $1 == --quit ]]; then pkill -f "$BIN"; zsh "${0:A:h}/unregister.sh" "$APP"; exit 0; fi
if [[ $1 == --shot ]]; then
  rm -f /tmp/isat.winid
  python3 "$ROOT/isa-build/tools/ipc.py" /tmp/isat.sock '["script-message","isa-ui","winid","/tmp/isat.winid"]' > /dev/null
  for i in {1..10}; do [ -s /tmp/isat.winid ] && break; sleep 0.2; done
  screencapture -x -o -l $(cat /tmp/isat.winid) "$2"; exit
fi
pkill -f "$BIN"; sleep 1
rm -f /tmp/isat.sock /tmp/isat-mpv.log /tmp/isa-preview.log /tmp/isa-preview-mpv.log
VIDEO="$1"; shift
open -n -g "$APP" --args --mpv-input-ipc-server=/tmp/isat.sock --mpv-log-file=/tmp/isat-mpv.log --mpv-mute=yes "$@" "$VIDEO"
for i in {1..30}; do [ -S /tmp/isat.sock ] && break; sleep 0.5; done
