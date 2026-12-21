#!/bin/bash
# Makes src/thumbs.js, the small effect pictures in the web studio's picker. Optional, and never committed (pictures).
cd "$(dirname "$0")/.." && python3 tools/build.py >/dev/null && python3 tools/thumbs.py && bash tools/dump.sh h_thumb2.html "" out/thumbs.txt
python3 - <<'P'
import re
t=[l for l in open('out/thumbs.txt').read().splitlines() if l.startswith('OUT:{')][-1][4:]
open('src/thumbs.js','w').write('var THUMBS = '+t+';\n'); print(t.count('data:image'),'pictures')
P
python3 tools/build.py
