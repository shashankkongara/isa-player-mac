#!/bin/zsh
# Black bar detector test: zsh isa-build/tools/bbtest.sh <movie> [more movies]
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
D=$ROOT/deps/lib
OUT=$ROOT/build.noindex/bbtest
mkdir -p $ROOT/build.noindex
if [[ ! -x $OUT || $ROOT/ISAPlayer/ISABlackBarDetector.m -nt $OUT ]]; then
  clang -fobjc-arc -O2 -I$ROOT/ISAPlayer -I$ROOT/deps/include \
    $D/libavcodec.63.dylib $D/libavformat.63.dylib $D/libavutil.61.dylib $D/libswscale.10.dylib \
    -framework Foundation -Wl,-rpath,$D \
    $ROOT/ISAPlayer/ISABlackBarDetector.m $ROOT/isa-build/tools/bbtest.m -o $OUT || exit 1
fi
$OUT "$@"
