#!/bin/zsh
# Build every library ISA Player's engine stands on from source: FFmpeg, libass, dav1d, libbluray, ...
# (libplacebo and libmpv come after, in build-engine.sh.) Nothing prebuilt is downloaded.
#
# Versions and options are the ones ISA Player has always been tested with: the set upstream shipped as
# prebuilt files in Nov 2026 (recipe: github.com/iina/deps-buildscripts). Every source is a fixed release
# with a checksum. FFmpeg's major versions (avcodec 63, ...) are named in ISAPlayer.xcodeproj.
#
# Result: depbuild/prefix (headers, .pc files, dylibs with @rpath names). Logs: depbuild/log/<library>.log
# Needs: Xcode, python3. About 5 minutes on Apple Silicon.
source "${0:A:h}/common.sh"
LOGS=$WORK/log
B=$WORK/build
rm -rf $PFX $B; mkdir -p $PFX/{lib/pkgconfig,include} $LOGS $B

# layer <name>...: run these libraries' recipes (do_<name>) side by side, at most 5 at a time and at low
# priority, each with its output in its own log. Stops with the end of the log when one fails.
JOBS=4
layer() {
  local l p running=5; local -A pids
  for l in "$@"; do
    while (( running >= 5 )); do
      running=0
      for p in ${(v)pids}; do kill -0 $p 2>/dev/null && running=$((running + 1)); done
      (( running < 5 )) || sleep 0.2
    done
    ( set -e; do_$l ) > $LOGS/$l.log 2>&1 &
    p=$!; pids[$l]=$p; running=$((running + 1))
  done
  for l in "$@"; do
    wait ${pids[$l]} || { tail -25 $LOGS/$l.log >&2; die "$l did not build (depbuild/log/$l.log)"; }
    print "    $l"
  done
}

auto() { # <folder> [configure options]   ./configure && make install
  local s=$SRC/$1 b=$B/$1; shift
  mkdir -p $b; cd $b
  CC=clang CXX=clang++ CFLAGS="$FLAGS -O2" CXXFLAGS="$FLAGS -O2" OBJCFLAGS="$FLAGS -O2" LDFLAGS="$FLAGS" \
    $s/configure --prefix=$PFX --host=aarch64-apple-darwin --enable-shared --disable-static "$@"
  # libvorbis adds a PowerPC-era linker flag that today's linker rejects.
  find . -name Makefile -exec sed -i '' 's/-force_cpusubtype_ALL//g' {} +
  make -j$JOBS
  make install
}
mes() { # <folder> [meson options]
  local s=$SRC/$1 b=$B/$1; shift
  meson setup $b $s --native-file $NATIVE --prefix=$PFX --libdir=lib --default-library=shared \
    --buildtype=release --wrap-mode=nodownload "$@"
  ninja -C $b -j$JOBS
  ninja -C $b install
}
cm() { # <folder> <path of CMakeLists in it> [cmake options]
  local s=$SRC/$1/$2 b=$B/$1; shift 2
  cmake -S $s -B $b -G Ninja -DCMAKE_INSTALL_PREFIX=$PFX -DCMAKE_PREFIX_PATH=$PFX \
    -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_NAME_DIR=$PFX/lib \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=$MINOS -DCMAKE_OSX_SYSROOT=$SDK \
    -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    "-DCMAKE_FIND_ROOT_PATH=$PFX;$SDK" -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
    -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
    -DCMAKE_FIND_FRAMEWORK=LAST "$@"
  cmake --build $b -j $JOBS
  cmake --install $b
}
pc() { # <name> <version> <libs> [include subfolder]   for the two libraries compiled directly below
  print "prefix=$PFX\nlibdir=\${prefix}/lib\nincludedir=\${prefix}/include\nName: $1\nDescription: $1" \
        "\nVersion: $2\nLibs: -L\${libdir} $3\nCflags: -I\${includedir}${4:+/$4}" > $PFX/lib/pkgconfig/$1.pc
}

log "Getting the sources"
GH=https://github.com XIPH=https://ftp.osuosl.org/pub/xiph/releases SF=https://downloads.sourceforge.net/project
VL=https://download.videolan.org/videolan
fetch $SF/freetype/freetype2/2.14.3/freetype-2.14.3.tar.xz 36bc4f1cc413335368ee656c42afca65c5a3987e8768cc28cf11ba775e785a5f freetype
fetch $GH/fribidi/fribidi/releases/download/v1.0.16/fribidi-1.0.16.tar.xz 1b1cde5b235d40479e91be2f0e88a309e3214c8ab470ec8a2744d82a5a9ea05c fribidi
fetch $GH/adah1972/libunibreak/releases/download/libunibreak_7_0/libunibreak-7.0.tar.gz 8c9a6e121736cd0d5c890ae3ae96f3f4010a19aa040f1dbded833a62a87717d3 libunibreak
fetch $GH/LuaJIT/LuaJIT/archive/8e6520a7aecd0517e792b359afbbfd7274791f5f.tar.gz 9c4c370559352e0622231d5a1f28e95ff56e2dce6308238e6588b0943aac5e63 luajit
fetch https://mujs.com/downloads/mujs-1.3.9.tar.gz 956d5a20dd4efe5aa58673558787b9e2539255f9bf62585e90e1921fa040d89d mujs
fetch https://www.freedesktop.org/software/uchardet/releases/uchardet-0.0.8.tar.xz e97a60cfc00a1c147a674b097bb1422abd9fa78a2d9ce3f3fdcc2e78a34ac5f0 uchardet
fetch $SF/lcms/lcms/2.19/lcms2-2.19.tar.gz 49e7e134e4299733dd0eda434fa468997a28ab3d33fa397c642b03644f552216 lcms2
fetch $VL/libudfread/libudfread-1.2.0.tar.xz bb477cbd4cfbfc7787d9d05b71ee5e70430f5cfebf1297497f7e83547958050f libudfread
fetch $GH/lz4/lz4/archive/refs/tags/v1.10.0.tar.gz 537512904744b35e232912055ccf8ec66d768639ff3abe5788d90d792ec5f48b lz4
fetch $GH/facebook/zstd/archive/refs/tags/v1.5.7.tar.gz 37d7284556b20954e56e1ca85b80226768902e2edabd3b649e9e72c0c9012ee3 zstd
fetch $GH/sekrit-twc/zimg/archive/refs/tags/release-3.0.6.tar.gz be89390f13a5c9b2388ce0f44a5e89364a20c1c57ce46d382b1fcc3967057577 zimg
fetch $SF/bs2b/libbs2b/3.1.0/libbs2b-3.1.0.tar.gz 6aaafd81aae3898ee40148dd1349aab348db9bfae9767d0e66e0b07ddd4b2528 libbs2b
fetch $SF/soxr/soxr-0.1.3-Source.tar.xz b111c15fdc8c029989330ff559184198c161100a59312f5dc19ddeb9b5a15889 soxr
fetch $GH/libjpeg-turbo/libjpeg-turbo/releases/download/3.1.4.1/libjpeg-turbo-3.1.4.1.tar.gz ecae8008e2cc9ade2f2c1bb9d5e6d4fb73e7c433866a056bd82980741571a022 jpeg-turbo
fetch https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.6.0.tar.gz e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564 libwebp
fetch $GH/AOMediaCodec/SVT-AV1/archive/refs/tags/v4.2.0.tar.gz d9cb8d5fccbed565d038ae304cb00c5610f1f62388868102ca22132e7844921b svt-av1
fetch https://code.videolan.org/videolan/dav1d/-/archive/1.5.3/dav1d-1.5.3.tar.bz2 e099f53253f6c247580c554d53a13f1040638f2066edc3c740e4c2f15174ce22 dav1d
fetch $XIPH/speex/speex-1.2.1.tar.gz 4b44d4f2b38a370a2d98a78329fefc56a0cf93d1c1be70029217baae6628feea speex
fetch $XIPH/ogg/libogg-1.3.6.tar.gz 83e6704730683d004d20e21b8f7f55dcb3383cdf84c0daedf30bde175f774638 libogg
fetch $XIPH/vorbis/libvorbis-1.3.7.tar.xz b33cc4934322bcbf6efcbacf49e3ca01aadbea4114ec9589d1b1e9d20f72954b libvorbis
fetch $GH/harfbuzz/harfbuzz/releases/download/14.2.1/harfbuzz-14.2.1.tar.xz a54a5d8e9380a41fbb762ce367bcbf7704792dfca0d93f1bbca86c5a57902e0e harfbuzz
fetch https://gitlab.freedesktop.org/fontconfig/fontconfig/-/archive/2.18.1/fontconfig-2.18.1.tar.gz e9309564717b6301230112b173f36c288489479d381d2f0add1210ca5b16ba7e fontconfig
fetch $GH/libarchive/libarchive/releases/download/v3.8.11/libarchive-3.8.11.tar.xz a3dc0872b1b39da34dc18ef1b944f0f11ffd37425d70ae04be679279f1cf43d2 libarchive
fetch https://breakfastquay.com/files/releases/rubberband-4.0.0.tar.bz2 af050313ee63bc18b35b2e064e5dce05b276aaf6d1aa2b8a82ced1fe2f8028e9 rubberband
fetch $VL/libbluray/1.4.1/libbluray-1.4.1.tar.xz 76b5dc40097f28dca4ebb009c98ed51321b2927453f75cc72cf74acd09b9f449 libbluray
fetch $GH/libass/libass/releases/download/0.17.5/libass-0.17.5.tar.xz 2dca25c0e0c837ddf00b52011b3f82cac1e4ddd3ad018227806b0c2288864acc libass
fetch https://ffmpeg.org/releases/ffmpeg-9.0.1.tar.xz cf38e0e28c7e5605942c4a77755349b0145804a397af37eb1fb4c77cb237f635 ffmpeg
fetch_git $GH/libjxl/libjxl.git v0.13.0 5a7da83447212fe4900fc29ce97430b881caa67e libjxl \
  third_party/brotli third_party/highway third_party/lcms

# --- recipes -----------------------------------------------------------------------------------
do_freetype()  { auto freetype --without-harfbuzz --without-png --without-brotli --without-bzip2 --with-zlib; }
do_fribidi()   { mes fribidi -Ddocs=false -Dtests=false; }
do_unibreak()  { auto libunibreak; }
do_luajit()    {
  rm -rf $B/luajit; cp -R $SRC/luajit $B/luajit
  make -C $B/luajit -j$JOBS DEFAULT_CC=clang XCFLAGS="-arch arm64 -mmacosx-version-min=$MINOS" PREFIX=$PFX amalg
  make -C $B/luajit install PREFIX=$PFX
}
do_mujs()      {
  rm -rf $B/mujs; cp -R $SRC/mujs $B/mujs
  make -C $B/mujs -j$JOBS CC=clang CFLAGS="$FLAGS -O2" LDFLAGS="$FLAGS" prefix=$PFX VERSION=1.3.9 release
  make -C $B/mujs prefix=$PFX VERSION=1.3.9 install install-shared
}
do_uchardet()  { cm uchardet . -DBUILD_STATIC=OFF -DBUILD_BINARY=OFF; }
do_lcms2()     { auto lcms2 --without-jpeg --without-tiff --without-zlib; }
do_udfread()   { mes libudfread -Denable_examples=false; }
do_lz4()       { cm lz4 build/cmake -DLZ4_BUILD_CLI=OFF -DLZ4_BUILD_LEGACY_LZ4C=OFF; }
do_zstd()      { cm zstd build/cmake -DZSTD_BUILD_PROGRAMS=OFF -DZSTD_BUILD_TESTS=OFF -DZSTD_BUILD_STATIC=OFF; }
do_soxr()      { cm soxr . -DBUILD_TESTS=OFF -DBUILD_EXAMPLES=OFF -DWITH_OPENMP=OFF -DWITH_LSR_BINDINGS=OFF; }
do_jpeg()      { cm jpeg-turbo . -DENABLE_SHARED=ON -DENABLE_STATIC=OFF -DWITH_TURBOJPEG=OFF; }
do_webp()      { cm libwebp . -DWEBP_BUILD_{ANIM_UTILS,CWEBP,DWEBP,GIF2WEBP,IMG2WEBP,VWEBP,WEBPINFO,WEBPMUX,EXTRAS}=OFF; }
do_svtav1()    { cm svt-av1 . -DBUILD_APPS=OFF -DBUILD_TESTING=OFF; }
do_jxl()       {
  cm libjxl . -DBUILD_TESTING=OFF -DCMAKE_CXX_STANDARD=17 \
    -DJPEGXL_ENABLE_{TOOLS,JPEGLI,DEVTOOLS,EXAMPLES,BENCHMARK,FUZZERS,MANPAGES,DOXYGEN,JNI,SKCMS,SJPEG,OPENEXR,TRANSCODE_JPEG}=OFF
}
do_dav1d()     { mes dav1d -Denable_tools=false -Denable_tests=false -Denable_examples=false; }
do_speex()     { auto speex --disable-ogg; }
do_ogg()       { auto libogg; }
do_vorbis()    { auto libvorbis; }
do_harfbuzz()  {
  mes harfbuzz -Dtests=disabled -Dbenchmark=disabled -Ddocs=disabled -Dintrospection=disabled \
    -Dfreetype=enabled -Dcoretext=enabled -Dglib=disabled -Dgobject=disabled -Dicu=disabled
}
do_fontconfig() { mes fontconfig -Dcache-build=disabled -Dtests=disabled -Dtools=disabled -Ddoc=disabled -Dnls=disabled; }
do_archive()   {
  cm libarchive . -DENABLE_INSTALL=ON -DENABLE_{LZ4,ZSTD,ZLIB}=ON \
    -DENABLE_{TEST,TAR,CPIO,CAT,UNZIP,OPENSSL,LIBB2,LZO,LZMA,BZip2,LIBXML2,EXPAT}=OFF
}
do_rubberband() {
  # Its header uses size_t without including it.
  sed -i '' 's/^#define RUBBERBAND_SYSUTILS_H$/&\
#include <cstddef>/' $SRC/rubberband/src/common/sysutils.h
  mes rubberband -Dfft=vdsp -Dresampler=builtin -Dcmdline=disabled
}
do_bluray()    {
  mes libbluray -Dbdj_jar=disabled -Denable_tools=false -Denable_examples=false -Denable_devtools=false -Dlibxml2=disabled
}
do_libass()    { auto libass --enable-fontconfig --disable-libtool-lock; }
do_ffmpeg()    {
  # One filter (yadif_videotoolbox) carries a Metal shader, and Xcode no longer includes the Metal compiler.
  # So the shader goes in as source text, "compiled" by a copy, and macOS compiles it when the filter is used.
  print '#!/bin/sh\nwhile [ $# -gt 0 ]; do case $1 in -o) out=$2; shift;; -*) ;; *) in=$1;; esac; shift; done' \
        '\n[ -z "$in" ] || cp "$in" "$out"' > $B/copy-shader
  chmod +x $B/copy-shader
  patch -p1 -d $SRC/ffmpeg < $ROOT/isa-build/ffmpeg-metal-source.patch
  mkdir -p $B/ffmpeg; cd $B/ffmpeg
  $SRC/ffmpeg/configure --prefix=$PFX --arch=arm64 --target-os=darwin --cc=clang --cxx=clang++ \
    --extra-cflags="$FLAGS -O2 -I$PFX/include" --extra-ldflags="$FLAGS -L$PFX/lib" --pkg-config=pkg-config \
    --metalcc=$B/copy-shader --metallib=$B/copy-shader --enable-gpl --enable-shared --disable-static --disable-programs --disable-doc --disable-debug \
    --enable-network --enable-securetransport --enable-videotoolbox --enable-audiotoolbox \
    --enable-lib{speex,vorbis,dav1d,ass,webp,jxl,svtav1,bs2b,soxr,rubberband,zimg,fontconfig,freetype,fribidi,harfbuzz}
  make -j$JOBS
  make install
}
# These two ship without a usable configure script (it would need autotools): a handful of plain source files.
do_bs2b()      {
  cd $SRC/libbs2b/src
  clang++ ${=FLAGS} -O2 -dynamiclib -x c bs2b.c -x c++ bs2bclass.cpp -o $PFX/lib/libbs2b.0.dylib \
    -install_name $PFX/lib/libbs2b.0.dylib -compatibility_version 1 -current_version 1
  ln -sf libbs2b.0.dylib $PFX/lib/libbs2b.dylib
  mkdir -p $PFX/include/bs2b; cp bs2b.h bs2bclass.h bs2btypes.h bs2bversion.h $PFX/include/bs2b/
  pc libbs2b 3.1.0 -lbs2b bs2b
}
do_zimg()      {
  setopt local_options extended_glob
  mkdir -p $B/zimg; cd $SRC/zimg
  local -a files=(src/zimg/**/*.cpp~*/x86/*)
  print -l $files | xargs -P $JOBS -I{} zsh -c \
    'clang++ '"$FLAGS"' -std=c++14 -O2 -DNDEBUG -fvisibility=hidden -DZIMG_ARM -Isrc/zimg -c $1 -o '"$B"'/zimg/${1//\//_}.o' _ {}
  clang++ ${=FLAGS} -dynamiclib $B/zimg/*.o -o $PFX/lib/libzimg.2.dylib \
    -install_name $PFX/lib/libzimg.2.dylib -compatibility_version 3 -current_version 3
  ln -sf libzimg.2.dylib $PFX/lib/libzimg.dylib
  cp src/zimg/api/zimg.h src/zimg/api/zimg++.hpp $PFX/include/
  pc zimg 3.0.6 -lzimg
}

log "Building the libraries"
layer svtav1 jxl freetype lcms2 fribidi unibreak luajit mujs uchardet udfread lz4 zstd zimg bs2b soxr jpeg webp \
      dav1d speex ogg rubberband
layer harfbuzz vorbis fontconfig archive
layer libass bluray
JOBS=$(sysctl -n hw.ncpu)
layer ffmpeg

# fontconfig has this folder's path built in. Without its files there it uses its built-in settings, as it
# does on any other Mac; with them, this Mac alone would behave differently.
rm -rf $PFX/etc $PFX/share/fontconfig

# --- give every dylib its @rpath name, so whatever links against the prefix carries the right names ----
log "Setting install names"
cd $PFX/lib
typeset -A soname
for f in *.dylib(.); do soname[$f]=$(otool -D $f | tail -1); done   # real files only, not links
for f in ${(k)soname}; do
  args=(-id @rpath/${soname[$f]:t})
  for dep in $(otool -L $f | tail -n +3 | awk '{print $1}'); do
    [[ $dep == $PFX/* || $dep == @rpath/* ]] && args+=(-change $dep @rpath/${dep:t})
  done
  for r in $(otool -l $f | awk '/cmd LC_RPATH/{f=1} f && / path /{print $2; f=0}'); do args+=(-delete_rpath $r); done
  install_name_tool $args $f 2>/dev/null
  codesign -f -s - $f 2>/dev/null
done
log "Libraries ready in depbuild/prefix"
