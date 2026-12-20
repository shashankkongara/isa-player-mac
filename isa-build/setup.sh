#!/bin/zsh
# One-time setup of a fresh ISA Player checkout (Apple Silicon Mac with Xcode and python3).
#
#   1. Builds every video library from source: FFmpeg, libass, dav1d, ... (build-libs.sh, ~3 min).
#   2. Builds ISA Player's engine on top: libplacebo + libmpv with Dolby Vision (build-engine.sh, ~1 min).
#      Both are skipped when ~/Library/Caches has a finished set of exactly this version.
#   3. Downloads yt-dlp and the plugins (download-extras.sh).
#
# All sources are fixed releases with checksums, so a changed download server can't change the player.
# Then build the app with: zsh isa-build/build.sh --install
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT/isa-build"
log() { print -P "%F{cyan}==> $*%f"; }

# A version is defined by everything that goes into the build.
LIBS_KEY=$(cat common.sh build-libs.sh ffmpeg-*.patch | shasum -a 256 | cut -c1-16)
KEY=$(cat common.sh build-libs.sh build-engine.sh MPV_COMMIT *.patch | shasum -a 256 | cut -c1-16)
CACHE=$HOME/Library/Caches/com.isaplayer.build/set-$KEY
STAMP=$ROOT/depbuild/prefix/.libs-key

if [[ -f $CACHE/.complete ]]; then
  log "Reusing the finished libraries from the cache ($KEY)"
  mkdir -p "$ROOT/deps/lib"
  cp "$CACHE"/*.dylib "$ROOT/deps/lib/"
else
  if [[ ! -f $STAMP || $(<$STAMP) != $LIBS_KEY ]]; then
    zsh build-libs.sh
    print $LIBS_KEY > $STAMP
  fi
  zsh build-engine.sh
  mkdir -p "$CACHE"
  cp "$ROOT"/deps/lib/*.dylib "$CACHE/"
  touch "$CACHE/.complete"
fi

zsh download-extras.sh
log "Setup done. Build with: zsh isa-build/build.sh --install"
