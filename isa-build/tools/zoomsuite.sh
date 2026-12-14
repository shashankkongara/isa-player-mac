#!/bin/zsh
# Black bar zoom, checked end to end in a test copy (never the user's player):
#   zsh isa-build/tools/zoomsuite.sh <file> <fixed|window|full> <keepWhole YES|NO> <presses> [play|pause] [start-seconds] [key|click]
# key: the B toggle as a key press would do it; button: the control bar button's own click (bar shown,
# mouse untouched); click: a real mouse click on it (moves the pointer: only when nobody is using the Mac).
# Each press is recorded for 6 s: the picture must move once and then stay put (no second zoom).
# "fixed" keeps the window's shape like full screen (isaTestFixedWindow: the layer zoom runs);
# "full" enters real full screen on the built-in display (takes that screen over while it runs).
# For every press of B it records what the display shows (zoomrec, display mode, window only),
# then checks mpv: the crop really reached the picture (video-out-params) and no zoom is left over.
# Prints one line per press and a final "zoomsuite: N ok, M bad".
emulate -L zsh
cd "${0:A:h}/../.."
F=$1 MODE=$2 KW=$3 N=$4 ST=${5:-play} AT=${6:-} HOW=${7:-key}
S=/tmp/isat.sock T=$(mktemp -d /tmp/isa-zoomsuite.XXXX)
I() { python3 isa-build/tools/ipc.py $S "$1" | sed 's/.*=> //' | python3 -c "import ast,sys; d=ast.literal_eval(sys.stdin.read()); print(d.get('data'))" 2>/dev/null; }
REC=$T/zoomrec; swiftc -O isa-build/tools/zoomrec.swift -o $REC 2>/dev/null || { echo "zoomrec build failed"; exit 1; }
CLICK=$T/click; [[ $HOW == click ]] && { swiftc -O isa-build/tools/click.swift -o $CLICK 2>/dev/null || { echo "click build failed"; exit 1; }; }
FIX=(); [[ $MODE == fixed ]] && FIX=(-isaTestFixedWindow YES)
START=(); [[ -n $AT ]] && START=(--mpv-start=$AT)
rm -f $S
zsh isa-build/tools/uitest.sh "$F" --mpv-geometry=1280x720 $START -isaBlackBarsKeepWholePicture $KW -isaAutoRemoveBlackBars NO $FIX -isaZoomLog $T/zoom.log >/dev/null 2>&1
for i in {1..40}; do [[ -S $S ]] && break; sleep 1; done
sleep 3; I '["script-message","isa-ui","tobuiltin"]' >/dev/null; sleep 5
I '["set_property","loop-file","inf"]' >/dev/null
if [[ $MODE == full ]]; then I '["script-message","isa-ui","fullscreen"]' >/dev/null; sleep 4; fi
[[ $ST == pause ]] && I '["set_property","pause",true]' >/dev/null
I "[\"script-message\",\"isa-ui\",\"winid\",\"$T/wid\"]" >/dev/null; sleep 0.3; W=$(cat $T/wid)
ok=0 bad=0
for n in $(seq $N); do
  if [[ $HOW == click ]]; then
    I "[\"script-message\",\"isa-ui\",\"barsbutton\",\"$T/btn\"]" >/dev/null; sleep 0.3
    read bx by < $T/btn; $CLICK $bx $by move; sleep 0.6
  fi
  (ISA_ZOOMREC_DISPLAY=1 $REC $W 6.0 $T/rec$n > $T/r$n.txt 2>&1 &)
  sleep 0.5
  if [[ $HOW == click ]]; then
    $CLICK $bx $by
    # move the mouse away from the bar so it can hide, as a viewer would
    $CLICK $bx $((by - 300)) move
  elif [[ $HOW == button ]]; then
    I '["script-message","isa-ui","clickbars"]' >/dev/null
  else
    I '["script-message","isa-ui","bars"]' >/dev/null
  fi
  sleep 6.2
  crop=$(I '["get_property","video-crop"]'); zoom=$(I '["get_property","video-zoom"]')
  outh=$(I '["get_property","video-out-params/crop-h"]'); fullh=$(I '["get_property","video-params/crop-h"]')
  rec=$(tail -1 $T/r$n.txt)
  moves=$(python3 isa-build/tools/zoommoves.py $T/r$n.txt)
  # What the screen shows after the zoom: rows of black at the top and bottom of the window.
  screencapture -x -o -l $W $T/after$n.png 2>/dev/null
  bars=$(python3 isa-build/tools/edgebars.py $T/after$n.png 2>/dev/null)
  ps=$(I '["get_property","panscan"]')
  want=$fullh; [[ -n $crop && $crop != None ]] && want=${${crop#*x}%%+*}
  verdict=ok
  [[ $outh != $want ]] && verdict="BAD(crop not on picture)"
  # Fill screen never crops; the zoom is the fill (0 when normal).
  [[ -n $crop && $crop != None ]] && verdict="BAD(crop set: $crop)"
  [[ $rec == *"black 0"* || $rec == "no move" ]] || verdict="BAD(black frame)"
  [[ $rec == *"backward 0"* || $rec == "no move" ]] || verdict="BAD(jumped back)"
  [[ $moves == "moves 0 "* || $moves == "moves 1 "* ]] || verdict="BAD(second move: $moves)"
  # Fill (Keep whole picture off, bars removed): no black band may be left on the screen.
  if [[ $KW == NO && $zoom != 0.0 && $MODE != window ]]; then
    [[ $bars == "0 0"* ]] || verdict="BAD(not filling: black rows $bars)"
  fi
  [[ $verdict == ok ]] && ok=$((ok+1)) || bad=$((bad+1))
  echo "press $n: crop='$crop' on picture h=$outh zoom=$zoom panscan=$ps black rows top/bottom=$bars | $rec | $moves | $verdict"
done
if [[ $MODE == full ]]; then I '["script-message","isa-ui","fullscreen"]' >/dev/null; sleep 3; fi
zsh isa-build/tools/uitest.sh --quit >/dev/null 2>&1
grep -c "not applied" $T/zoom.log 2>/dev/null | sed 's/^/crop re-applied (mpv dropped it): /'
echo "zoomsuite: $ok ok, $bad bad  (logs $T)"
