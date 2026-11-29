#!/bin/zsh
# One-time setup of a fresh ISA Player checkout (Apple Silicon Mac with Xcode).
#
#   1. Downloads IINA's prebuilt libraries (FFmpeg, libass, ...), yt-dlp and plugins.
#   2. Checks the libraries against isa-build/iina-dylibs.sha256 (the set ISA Player was tested with).
#   3. Builds ISA Player's engine (libmpv + libplacebo with Dolby Vision support) from source,
#      or reuses a cached build of the same engine version from ~/Library/Caches.
#
# Then build the app with: zsh isa-build/build.sh --install
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
log() { print -P "%F{cyan}==> $*%f"; }

log "Downloading IINA's prebuilt libraries, yt-dlp and plugins"
./other/download_libs.sh

log "Checking libraries against isa-build/iina-dylibs.sha256"
if ! (cd deps/lib && shasum -a 256 -c --quiet "$ROOT/isa-build/iina-dylibs.sha256"); then
  print -P "%F{red}IINA's download now serves different libraries than ISA Player was tested with.%f"
  print "Their URL always serves IINA's latest set. Options: rebuild the engine against the new set"
  print "(update the FFmpeg version pins in isa-build/build-engine.sh), then refresh the pins:"
  print "  (cd deps/lib && shasum -a 256 \$(cut -c67- ../../isa-build/iina-dylibs.sha256)) > isa-build/iina-dylibs.sha256"
  exit 1
fi

# The engine version is defined by the mpv commit, the libplacebo patch and the build script.
KEY=$(cat isa-build/MPV_COMMIT isa-build/libplacebo-rect-texture-fix.patch isa-build/build-engine.sh | shasum -a 256 | cut -c1-16)
CACHE=$HOME/Library/Caches/com.isaplayer.build/engine-$KEY
if [[ -f $CACHE/libmpv.2.dylib && -f $CACHE/libplacebo.387.dylib ]]; then
  log "Reusing cached engine build ($KEY)"
  cp "$CACHE/libmpv.2.dylib" "$CACHE/libplacebo.387.dylib" deps/lib/
  rm -f deps/lib/libplacebo.360.dylib
else
  zsh isa-build/build-engine.sh
  mkdir -p "$CACHE"
  cp deps/lib/libmpv.2.dylib deps/lib/libplacebo.387.dylib "$CACHE/"
fi

log "Setup done. Build with: zsh isa-build/build.sh --install"
