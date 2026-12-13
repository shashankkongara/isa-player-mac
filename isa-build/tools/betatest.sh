#!/bin/zsh
# Start the Beta build muted and in the background (never takes focus, never touches ISA Player):
#   zsh isa-build/tools/betatest.sh <video> [extra --mpv-... options]
# then drive it with: python3 isa-build/tools/ipc.py /tmp/isab.sock '["script-message","isa-ui","hover","0.4"]'
# and capture its window with: zsh isa-build/tools/betatest.sh --shot out.png
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
APP="$ROOT/build-beta.noindex/Build/Products/Release/ISA Player Beta.app"
BIN="Release/ISA Player Beta.app/Contents/MacOS"
if [[ $1 == --quit ]]; then pkill -f "$BIN"; exit 0; fi
if [[ $1 == --shot ]]; then
  rm -f /tmp/isab.winid
  python3 "$ROOT/isa-build/tools/ipc.py" /tmp/isab.sock '["script-message","isa-ui","winid","/tmp/isab.winid"]' > /dev/null
  for i in {1..10}; do [ -s /tmp/isab.winid ] && break; sleep 0.2; done
  screencapture -x -o -l $(cat /tmp/isab.winid) "$2"; exit
fi
pkill -f "$BIN"; sleep 1
rm -f /tmp/isab.sock /tmp/isab-mpv.log /tmp/isa-preview.log /tmp/isa-preview-mpv.log
VIDEO="$1"; shift
open -n -g "$APP" --args --mpv-input-ipc-server=/tmp/isab.sock --mpv-log-file=/tmp/isab-mpv.log --mpv-mute=yes "$@" "$VIDEO"
for i in {1..30}; do [ -S /tmp/isab.sock ] && break; sleep 0.5; done
