#!/bin/bash
# dump.sh <page in out/> <hash> <file>: runs a page and keeps what it printed as "OUT:…"
ROOT=$(cd "$(dirname "$0")/.." && pwd); O=$ROOT/out; U=$(mktemp -d)
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --use-angle=metal --window-size=1440,1990 --hide-scrollbars --virtual-time-budget=600000 --run-all-compositor-stages-before-draw --user-data-dir="$U" --dump-dom "file://$O/$1#$2" 2>/dev/null | grep -o 'OUT:.*' | sed 's/<\/pre>.*//' > "$3"
rm -rf "$U"
