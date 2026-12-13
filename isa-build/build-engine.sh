#!/bin/zsh
# Build ISA Player's playback engine from source: libplacebo 7.387 (patched) + libmpv (mpv master).
#
# Why: IINA's prebuilt libmpv (mpv 0.41) only exposes the old "gpu" renderer to apps, which drops
# Dolby Vision reshaping (profile 5 files show violet/green). mpv master lets apps use "gpu-next".
#
# The new libraries are built against IINA's prebuilt FFmpeg 9.0.1 & friends already in deps/lib.
# Result: deps/lib/libmpv.2.dylib and deps/lib/libplacebo.387.dylib (arm64, ad-hoc signed).
#
# Needs: Xcode (clang, swiftc), python3. meson/ninja/pkgconf are installed with pip --user if missing.
# Work folder: depbuild/ (gitignored). Takes about 5 minutes on Apple Silicon.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$ROOT/depbuild
SRC=$WORK/src
PFX=$WORK/prefix
DEPS=$ROOT/deps/lib
MPV_COMMIT=$(cat "$ROOT/isa-build/MPV_COMMIT")
LIBPLACEBO_TAG=v7.387.0
JOBS=$(sysctl -n hw.ncpu)

log() { print -P "%F{cyan}==> $*%f"; }
die() { print -P "%F{red}error: $*%f" >&2; exit 1; }

[[ -f $DEPS/libavcodec.63.dylib ]] || die "deps/lib has no IINA libraries yet - run isa-build/setup.sh"

# --- build tools -------------------------------------------------------------------------------
PYBIN=$(python3 -c 'import site; print(site.USER_BASE)')/bin
export PATH=$PYBIN:$PATH
if ! command -v meson >/dev/null || ! command -v ninja >/dev/null || ! command -v pkgconf >/dev/null; then
  log "Installing meson, ninja, pkgconf (pip --user)"
  python3 -m pip install --user --quiet meson ninja pkgconf
fi

# --- sources (pinned, checksummed; same versions as IINA's deps-buildscripts) ------------------
mkdir -p "$SRC"
fetch() { # url sha256 file
  local url=$1 sum=$2 file=$SRC/$3
  if [[ ! -f $file ]] || [[ $(shasum -a 256 "$file" | cut -d' ' -f1) != "$sum" ]]; then
    log "Downloading $3"
    curl -fsSL -o "$file" "$url"
  fi
  [[ $(shasum -a 256 "$file" | cut -d' ' -f1) == "$sum" ]] || die "checksum mismatch for $3"
  tar -xf "$file" -C "$SRC"
}
fetch https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz 8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e ffmpeg.tar.xz
fetch https://github.com/libass/libass/releases/download/0.17.5/libass-0.17.5.tar.xz 2dca25c0e0c837ddf00b52011b3f82cac1e4ddd3ad018227806b0c2288864acc libass.tar.xz
fetch https://downloads.sourceforge.net/project/lcms/lcms/2.20/lcms2-2.20.tar.gz 18ff5504fa9cc8a2b1f3591180d90ead16c8a2ea78e530523b46eab70e1ca6b9 lcms2.tar.gz
fetch https://github.com/sekrit-twc/zimg/archive/refs/tags/release-3.0.6.tar.gz be89390f13a5c9b2388ce0f44a5e89364a20c1c57ce46d382b1fcc3967057577 zimg.tar.gz
fetch https://breakfastquay.com/files/releases/rubberband-4.0.0.tar.bz2 af050313ee63bc18b35b2e064e5dce05b276aaf6d1aa2b8a82ced1fe2f8028e9 rubberband.tar.bz2
fetch https://www.freedesktop.org/software/uchardet/releases/uchardet-0.0.8.tar.xz e97a60cfc00a1c147a674b097bb1422abd9fa78a2d9ce3f3fdcc2e78a34ac5f0 uchardet.tar.xz
fetch https://download.videolan.org/videolan/libbluray/1.5.0/libbluray-1.5.0.tar.xz f676408e91a5d321abf8b8d4dfdae36205c297dab5c54c3ec519639025f474a2 libbluray.tar.xz
fetch https://github.com/libarchive/libarchive/releases/download/v3.8.11/libarchive-3.8.11.tar.xz a3dc0872b1b39da34dc18ef1b944f0f11ffd37425d70ae04be679279f1cf43d2 libarchive.tar.xz
fetch https://github.com/LuaJIT/LuaJIT/archive/8e6520a7aecd0517e792b359afbbfd7274791f5f.tar.gz 9c4c370559352e0622231d5a1f28e95ff56e2dce6308238e6588b0943aac5e63 luajit.tar.gz
fetch https://mujs.com/downloads/mujs-1.3.11.tar.gz 456a395769daf110a30f9bf6f793044261e261481d5dca33b63cdc8714774ca4 mujs.tar.gz

if [[ ! -d $SRC/libplacebo/.git ]]; then
  log "Cloning libplacebo $LIBPLACEBO_TAG"
  git -c advice.detachedHead=false clone -q --recurse-submodules --depth 1 --branch $LIBPLACEBO_TAG \
    https://code.videolan.org/videolan/libplacebo.git "$SRC/libplacebo"
fi
if [[ ! -d $SRC/mpv/.git ]]; then
  log "Fetching mpv $MPV_COMMIT"
  git init -q "$SRC/mpv"
  git -C "$SRC/mpv" fetch -q --depth 1 https://github.com/mpv-player/mpv.git "$MPV_COMMIT"
  git -C "$SRC/mpv" -c advice.detachedHead=false checkout -q FETCH_HEAD
fi

# --- staging prefix: headers matching the bundled dylibs, unversioned links, pkg-config files ----
log "Preparing staging prefix"
rm -rf "$PFX"
INC=$PFX/include LIB=$PFX/lib PC=$PFX/lib/pkgconfig
mkdir -p $INC $LIB $PC

for l in libavcodec libavformat libavutil libavfilter libswscale libswresample libavdevice; do
  mkdir -p $INC/$l
  cp $SRC/ffmpeg-9.0.2/$l/*.h $INC/$l/
  # The bundled dylibs are FFmpeg 9.0.1 (micro 101). mpv exits at startup if it was built
  # against newer headers than the libraries it loads, so pin the header micro versions.
  U=${${l#lib}:u}
  for h in $INC/$l/version.h $INC/$l/version_major.h; do
    [[ -f $h ]] && sed -i '' -E "s/(#define LIB${U}_VERSION_MICRO[[:space:]]+)[0-9]+/\1101/" $h
  done
done
cp "$ROOT/deps/include/libavutil/avconfig.h" $INC/libavutil/avconfig.h
printf '#ifndef AVUTIL_FFVERSION_H\n#define AVUTIL_FFVERSION_H\n#define FFMPEG_VERSION "9.0.1"\n#endif\n' > $INC/libavutil/ffversion.h

mkdir -p $INC/ass $INC/rubberband $INC/uchardet $INC/libbluray $INC/luajit-2.1
cp $SRC/libass-0.17.5/libass/ass.h $SRC/libass-0.17.5/libass/ass_types.h $INC/ass/
cp $SRC/lcms2-2.20/include/lcms2.h $SRC/lcms2-2.20/include/lcms2_plugin.h $INC/
cp $SRC/zimg-release-3.0.6/src/zimg/api/zimg.h $INC/
cp $SRC/rubberband-4.0.0/rubberband/*.h $INC/rubberband/
cp $SRC/uchardet-0.0.8/src/uchardet.h $INC/uchardet/
B=$SRC/libbluray-1.5.0/src
cp $B/libbluray/bluray.h $B/libbluray/keys.h $B/libbluray/player_settings.h $B/libbluray/decoders/overlay.h \
   $B/libbluray/bdnav/meta_data.h $B/libbluray/bdnav/clpi_data.h $B/util/log_control.h $B/file/filesystem.h $INC/libbluray/
sed -e 's/@BLURAY_VERSION_MAJOR@/1/; s/@BLURAY_VERSION_MINOR@/5/; s/@BLURAY_VERSION_MICRO@/0/' \
  $B/libbluray/bluray-version.h.in > $INC/libbluray/bluray-version.h
cp $SRC/libarchive-3.8.11/libarchive/archive.h $SRC/libarchive-3.8.11/libarchive/archive_entry.h $INC/
LJ=$SRC/LuaJIT-8e6520a7aecd0517e792b359afbbfd7274791f5f/src
cp $LJ/lua.h $LJ/lualib.h $LJ/lauxlib.h $LJ/luaconf.h $LJ/lua.hpp $INC/luajit-2.1/
cp $SRC/mujs-1.3.11/mujs.h $INC/

link() { ln -sf "$DEPS/$2" "$LIB/$1"; }
link libavcodec.dylib libavcodec.63.dylib;   link libavformat.dylib libavformat.63.dylib
link libavutil.dylib libavutil.61.dylib;     link libavfilter.dylib libavfilter.12.dylib
link libswscale.dylib libswscale.10.dylib;   link libswresample.dylib libswresample.7.dylib
link libavdevice.dylib libavdevice.63.dylib; link libass.dylib libass.9.dylib
link liblcms2.dylib liblcms2.2.dylib;        link libzimg.dylib libzimg.2.dylib
link librubberband.dylib librubberband.3.dylib; link libuchardet.dylib libuchardet.0.dylib
link libbluray.dylib libbluray.3.dylib;      link libarchive.dylib libarchive.13.dylib
link libluajit-5.1.dylib libluajit-5.1.2.dylib; link libmujs.dylib libmujs.dylib

pc() { # name version libs [include-subdir]
  local sub=${4:-}
  cat > $PC/$1.pc <<EOF
prefix=$PFX
includedir=\${prefix}/include
libdir=\${prefix}/lib
Name: $1
Description: $1 (ISA Player bundled)
Version: $2
Cflags: -I\${includedir}${sub:+/$sub}
Libs: -L\${libdir} $3
EOF
}
pc libavcodec 63.1.101 -lavcodec;   pc libavformat 63.1.101 -lavformat
pc libavutil 61.1.101 -lavutil;     pc libavfilter 12.1.101 -lavfilter
pc libswscale 10.1.101 -lswscale;   pc libswresample 7.1.101 -lswresample
pc libavdevice 63.1.101 -lavdevice; pc libass 0.17.4 -lass
pc lcms2 2.18 -llcms2;              pc zimg 3.0.6 -lzimg
pc rubberband 4.0.0 -lrubberband;   pc uchardet 0.0.8 -luchardet uchardet
pc libbluray 1.4.0 -lbluray;        pc libarchive 3.8.0 -larchive
pc luajit 2.1.0 -lluajit-5.1 luajit-2.1; pc mujs 1.3.11 -lmujs

NATIVE=$WORK/native-arm64.ini
cat > $NATIVE <<EOF
[binaries]
c = 'clang'
cpp = 'clang++'
objc = 'clang'
objcpp = 'clang++'
ar = 'ar'
strip = 'strip'
pkg-config = '$PYBIN/pkgconf'

[built-in options]
c_args = ['-arch', 'arm64', '-mmacosx-version-min=12.0']
c_link_args = ['-arch', 'arm64', '-mmacosx-version-min=12.0']
cpp_args = ['-arch', 'arm64', '-mmacosx-version-min=12.0']
cpp_link_args = ['-arch', 'arm64', '-mmacosx-version-min=12.0']
objc_args = ['-arch', 'arm64', '-mmacosx-version-min=12.0']
objc_link_args = ['-arch', 'arm64', '-mmacosx-version-min=12.0']
EOF
export PKG_CONFIG_LIBDIR=$PC PKG_CONFIG_PATH=

# --- libplacebo -----------------------------------------------------------------------------
log "Building libplacebo $LIBPLACEBO_TAG (with rectangle-texture fix)"
cd $SRC/libplacebo
git checkout -q -- src/shaders/sampling.c
patch -s -p1 < "$ROOT/isa-build/libplacebo-rect-texture-fix.patch"
rm -rf $WORK/build-placebo
meson setup $WORK/build-placebo $SRC/libplacebo --native-file $NATIVE --prefix=$PFX --buildtype=release \
  -Dvulkan=disabled -Dopengl=enabled -Dd3d11=disabled -Ddemos=false -Dtests=false \
  -Dshaderc=disabled -Dglslang=disabled -Dlcms=enabled -Dlibdovi=disabled > $WORK/placebo-setup.log
ninja -C $WORK/build-placebo -j$JOBS > $WORK/placebo-build.log
ninja -C $WORK/build-placebo install > /dev/null

# --- mpv --------------------------------------------------------------------------------------
log "Building libmpv ($MPV_COMMIT, with subtitle crop and subtitle upload fixes)"
git -C $SRC/mpv checkout -q -- video/out/gpu_next/video.c
patch -s -d $SRC/mpv -p1 < "$ROOT/isa-build/mpv-subtitle-crop-fix.patch"
patch -s -d $SRC/mpv -p1 < "$ROOT/isa-build/mpv-subtitle-upload-fix.patch"
rm -rf $WORK/build-mpv
meson setup $WORK/build-mpv $SRC/mpv --native-file $NATIVE --prefix=$PFX --buildtype=release \
  -Dlibmpv=true -Dcplayer=false -Dmacos-cocoa-cb=disabled -Dmacos-touchbar=disabled \
  -Dmacos-media-player=disabled -Dmanpage-build=disabled -Dtests=false -Dlua=luajit \
  -Djavascript=enabled -Dlcms2=enabled -Dvulkan=disabled -Dgl=enabled -Dzimg=enabled \
  -Dlibbluray=enabled -Dlibarchive=enabled -Duchardet=enabled -Djpeg=disabled -Drubberband=enabled \
  -Dswift-flags="-target arm64-apple-macosx12.0" > $WORK/mpv-setup.log
ninja -C $WORK/build-mpv -j$JOBS > $WORK/mpv-build.log

# --- install into deps/lib ------------------------------------------------------------------
log "Installing into deps/lib"
cp $PFX/lib/libplacebo.387.dylib $DEPS/libplacebo.387.dylib
cp $WORK/build-mpv/libmpv.2.dylib $DEPS/libmpv.2.dylib
chmod u+w $DEPS/libplacebo.387.dylib $DEPS/libmpv.2.dylib
install_name_tool -id @rpath/libplacebo.387.dylib $DEPS/libplacebo.387.dylib 2>/dev/null
install_name_tool -change $PFX/lib/libplacebo.387.dylib @rpath/libplacebo.387.dylib $DEPS/libmpv.2.dylib 2>/dev/null
codesign -f -s - $DEPS/libplacebo.387.dylib $DEPS/libmpv.2.dylib 2>/dev/null
rm -f $DEPS/libplacebo.360.dylib
otool -L $DEPS/libmpv.2.dylib | grep -q '@rpath/libplacebo.387.dylib' || die "libmpv does not link @rpath/libplacebo.387.dylib"
log "Engine ready: deps/lib/libmpv.2.dylib + deps/lib/libplacebo.387.dylib"
