#!/bin/bash
# Moves every dial of every effect from lowest to highest and measures the difference (long: many minutes).
cd "$(dirname "$0")/.." && python3 tools/build.py && python3 tools/dials.py && mkdir -p out/dials
for th in ${1:-gr dd}; do for kl in isa:info subs:pill settings:info back:capsules play:info audio:capsules seek:pill volS:pill isa:panel seek:info volS:info play:pill play:panel play:capsules isa:pill speed:capsules; do echo "$th ${kl%%:*} ${kl##*:}"; done; done | xargs -P 4 -L 1 bash -c 'bash tools/dump.sh h_dials.html "$0|$1|$2" "out/dials/$0_$1_$2.txt"'
python3 tools/dials_report.py
