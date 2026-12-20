# Shared by build-libs.sh and build-engine.sh (sourced, zsh): folders, tools, downloads, compiler flags.
set -euo pipefail
ROOT=$(cd "$(dirname "${(%):-%x}")/.." && pwd)
WORK=$ROOT/depbuild
SRC=$WORK/src
PFX=$WORK/prefix            # everything is installed here first: headers, .pc files, dylibs
DEPS=$ROOT/deps/lib         # what Xcode links and copies into the app
CACHE_ROOT=$HOME/Library/Caches/com.isaplayer.build
TARBALLS=$CACHE_ROOT/sources
JOBS=$(sysctl -n hw.ncpu)
MINOS=12.0                  # the app's MACOSX_DEPLOYMENT_TARGET
SDK=$(xcrun --show-sdk-path)
FLAGS="-arch arm64 -mmacosx-version-min=$MINOS -isysroot $SDK"

log() { print -P "%F{cyan}==> $*%f"; }
die() { print -P "%F{red}error: $*%f" >&2; exit 1; }

[[ $(uname -m) == arm64 ]] || die "ISA Player builds on Apple Silicon only"
mkdir -p $SRC $TARBALLS

# Build tools at fixed versions in their own Python environment: no Homebrew, nothing left on the system.
TOOLS=$WORK/tools
TOOL_PINS=(meson==1.11.1 ninja==1.13.0 pkgconf==2.5.1.post1 cmake==4.3.2)
if [[ ! -f $TOOLS/.pins || $(<$TOOLS/.pins) != "$TOOL_PINS" ]]; then
  log "Installing build tools ($TOOL_PINS)"
  rm -rf $TOOLS
  python3 -m venv $TOOLS
  $TOOLS/bin/pip install --quiet --disable-pip-version-check $TOOL_PINS
  ln -sf pkgconf $TOOLS/bin/pkg-config
  print -r -- "$TOOL_PINS" > $TOOLS/.pins
fi
# Only these tools and the system's own: a Homebrew library or tool on this Mac must not leak in.
export PATH=$TOOLS/bin:/usr/bin:/bin:/usr/sbin:/sbin
export MACOSX_DEPLOYMENT_TARGET=$MINOS PKG_CONFIG_LIBDIR=$PFX/lib/pkgconfig PKG_CONFIG_PATH=
unset CPATH LIBRARY_PATH CFLAGS CXXFLAGS CPPFLAGS LDFLAGS 2>/dev/null || true

NATIVE=$WORK/native-arm64.ini
{
  print "[binaries]\nc = 'clang'\ncpp = 'clang++'\nobjc = 'clang'\nobjcpp = 'clang++'\nar = 'ar'\nstrip = 'strip'"
  print "pkg-config = '$TOOLS/bin/pkgconf'\n\n[built-in options]"
  for l in c cpp objc objcpp; do for k in args link_args; do
    print "${l}_$k = ['-arch', 'arm64', '-mmacosx-version-min=$MINOS']"
  done; done
} > $NATIVE

# fetch <url> <sha256> <folder>: download once (kept in the cache), check, unpack into $SRC/<folder>.
fetch() {
  local url=$1 sum=$2 dir=$SRC/$3 file=$TARBALLS/${2[1,12]}-${1:t}
  if [[ ! -f $file || $(shasum -a 256 $file | cut -d' ' -f1) != $sum ]]; then
    log "Downloading $3"
    curl -fsSL --retry 3 --retry-delay 3 -o $file.part $url || die "download failed: $url"
    [[ $(shasum -a 256 $file.part | cut -d' ' -f1) == $sum ]] || die "checksum mismatch for $url"
    mv $file.part $file
  fi
  rm -rf $dir; mkdir -p $dir
  tar -xf $file -C $dir --strip-components 1
}

# fetch_git <url> <tag> <commit> <folder> [submodule ...]: a tag, checked against the commit it must be.
fetch_git() {
  local url=$1 tag=$2 commit=$3 dir=$SRC/$4; shift 4
  if [[ ! -d $dir/.git || $(git -C $dir rev-parse HEAD 2>/dev/null) != $commit ]]; then
    log "Cloning ${dir:t} $tag"
    rm -rf $dir
    git -c advice.detachedHead=false clone -q --depth 1 --branch $tag $url $dir
    [[ $(git -C $dir rev-parse HEAD) == $commit ]] || die "${dir:t} $tag is no longer commit $commit"
  fi
  git -C $dir reset -q --hard
  (( $# == 0 )) || git -C $dir submodule update -q --init --depth 1 -- "$@"
}
