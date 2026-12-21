#!/bin/bash
# shot.sh <name> "<theme>|<rest|hover|press|click|prev|seek|land|jump>|<control>|<seconds>|<x>|<paused>|<opts>" [scale] [height]
# e.g. shot.sh play "gr|press|play|0.35" 2 760     opts: lay=pill,fx=audio:18,bd=dusk,rm=1,focus=1  -> out/shots/<name>.png
ROOT=$(cd "$(dirname "$0")/.." && pwd); O=$ROOT/out; U=$(mktemp -d)
mkdir -p "$O/shots"
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --use-angle=metal --force-device-scale-factor=${3:-1} --window-size=1440,${4:-1990} --hide-scrollbars --virtual-time-budget=20000 --user-data-dir="$U" --screenshot="$O/shots/$1.png" "file://$O/h_test.html#$2" >/dev/null 2>&1
rm -rf "$U"; echo "$O/shots/$1.png"
