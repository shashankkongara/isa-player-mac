#!/bin/zsh
# Build ISA Player's playback engine from source: libplacebo 7.387 (patched) + libmpv (mpv master).
#
# Why: upstream's libmpv (mpv 0.41) only exposes the old "gpu" renderer to apps, which drops
# Dolby Vision reshaping (profile 5 files show violet/green). mpv master lets apps use "gpu-next".
#
# Stands on the libraries build-libs.sh left in depbuild/prefix. Then copies the whole set the app uses
# into deps/lib (arm64, ad-hoc signed). About 1 minute on Apple Silicon.
source "${0:A:h}/common.sh"
[[ -f $PFX/lib/pkgconfig/libavcodec.pc ]] || die "no libraries yet - run isa-build/setup.sh"
MPV_COMMIT=$(<$ROOT/isa-build/MPV_COMMIT)

fetch_git https://code.videolan.org/videolan/libplacebo.git v7.387.0 275f7dea27924cdd34ab2e6c20e448b6bc4fab65 \
  libplacebo 3rdparty/fast_float 3rdparty/glad 3rdparty/jinja 3rdparty/markupsafe 3rdparty/Vulkan-Headers
if [[ ! -d $SRC/mpv/.git || $(git -C $SRC/mpv rev-parse HEAD 2>/dev/null) != $MPV_COMMIT ]]; then
  log "Fetching mpv $MPV_COMMIT"
  rm -rf $SRC/mpv
  git init -q $SRC/mpv
  git -C $SRC/mpv fetch -q --depth 1 https://github.com/mpv-player/mpv.git $MPV_COMMIT
  git -C $SRC/mpv -c advice.detachedHead=false checkout -q FETCH_HEAD
fi
git -C $SRC/mpv reset -q --hard

# --- libplacebo -----------------------------------------------------------------------------
log "Building libplacebo (with rectangle-texture fix)"
cd $SRC/libplacebo
patch -s -p1 < "$ROOT/isa-build/libplacebo-rect-texture-fix.patch"
rm -rf $WORK/build-placebo
meson setup $WORK/build-placebo $SRC/libplacebo --native-file $NATIVE --prefix=$PFX --buildtype=release \
  -Dvulkan=disabled -Dopengl=enabled -Dd3d11=disabled -Ddemos=false -Dtests=false \
  -Dshaderc=disabled -Dglslang=disabled -Dlcms=enabled -Dlibdovi=disabled > $WORK/placebo-setup.log
ninja -C $WORK/build-placebo -j$JOBS > $WORK/placebo-build.log
ninja -C $WORK/build-placebo install > /dev/null

# --- mpv --------------------------------------------------------------------------------------
log "Building libmpv ($MPV_COMMIT, with subtitle crop and subtitle upload fixes)"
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

# --- the set the app uses → deps/lib ------------------------------------------------------------
log "Installing into deps/lib"
cp $WORK/build-mpv/libmpv.2.dylib $PFX/lib/libmpv.2.dylib
NEW=$DEPS.new; rm -rf $NEW; mkdir -p $NEW
# The app's list is the one in the Xcode project ("Copy Dylibs").
for f in $(grep -oE 'lib[A-Za-z0-9_.-]+\.dylib in Copy Dylibs' $ROOT/ISAPlayer.xcodeproj/project.pbxproj | cut -d' ' -f1 | sort -u); do
  [[ -f $PFX/lib/$f ]] || die "the Xcode project needs $f, which the build did not produce"
  cp -L $PFX/lib/$f $NEW/$f
  chmod u+w $NEW/$f
done
for f in $NEW/{libplacebo.387,libmpv.2}.dylib; do
  args=(-id @rpath/${f:t})
  for dep in $(otool -L $f | awk 'NR>2 {print $1}'); do
    [[ $dep == $PFX/* ]] && args+=(-change $dep @rpath/${dep:t})
  done
  install_name_tool $args $f 2>/dev/null
done
codesign -f -s - $NEW/*.dylib 2>/dev/null
# Every library may only load macOS's own libraries and others of this set.
for f in $NEW/*.dylib; do
  for dep in $(otool -L $f | awk 'NR>1 {print $1}'); do
    case $dep in
      /usr/lib/*|/System/*) ;;
      @rpath/*) [[ -f $NEW/${dep:t} ]] || die "${f:t} needs ${dep:t}, which is not in the app's set" ;;
      *) die "${f:t} loads $dep, which other Macs don't have" ;;
    esac
  done
done
rm -rf $DEPS; mv $NEW $DEPS
log "Engine ready: $(ls $DEPS | wc -l | tr -d ' ') libraries in deps/lib"
