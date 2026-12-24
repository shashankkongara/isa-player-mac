#!/bin/zsh
# Build ISA Player (Release, Apple Silicon, ad-hoc signed).
#   zsh isa-build/build.sh                    build.noindex/Build/Products/Release/ISA Player.app
#   zsh isa-build/build.sh --install          also copy it to /Applications. An open ISA Player keeps
#                                             running the old version; the new one starts next launch.
#   ISA_DERIVED=build-test.noindex zsh isa-build/build.sh
#                                             a test copy in another folder, leaving build.noindex
#                                             (the copy that may be playing) alone.
#   zsh isa-build/build.sh --scenes-beta [--install]
#                                             "ISA Player Scenes Beta", an app of its own (until favorite scenes are merged)
# Output goes to build.noindex/ so Spotlight doesn't list build copies next to installed apps.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

NAME="ISA Player"; BUNDLE_ID=com.isaplayer.app; DERIVED=${ISA_DERIVED:-build.noindex}; INSTALL=0
# A test copy (ISA_DERIVED set to anything but build.noindex) gets its own bundle id, so it keeps its own
# settings, caches, history and Keychain items and can never change the user's real preferences.
[[ $DERIVED != build.noindex ]] && BUNDLE_ID=com.isaplayer.app.test
for arg in "$@"; do
  case $arg in
    --install) INSTALL=1 ;;
    --scenes-beta) NAME="ISA Player Scenes Beta"; BUNDLE_ID=com.isaplayer.scenesbeta; DERIVED=build-scenes.noindex ;;
    *) echo "unknown option $arg" >&2; exit 2 ;;
  esac
done
if [[ $INSTALL == 1 && $BUNDLE_ID == com.isaplayer.app.test ]]; then
  echo "A test copy (ISA_DERIVED=$DERIVED) can't be installed; build without ISA_DERIVED." >&2; exit 2
fi

if [[ ! -f deps/lib/libplacebo.387.dylib ]]; then
  echo "The engine isn't set up yet - run: zsh isa-build/setup.sh" >&2
  exit 1
fi

# A test of Settings > App Icon leaves a custom icon on the build copy, and a bundle with one can't be signed. The mark that says
# "has a custom icon" goes as well: without the file it makes the app look like a plain folder.
rm -f "$DERIVED/Build/Products/Release/$NAME.app/"$'Icon\r'
xattr -d com.apple.FinderInfo "$DERIVED/Build/Products/Release/$NAME.app" 2>/dev/null || true
echo "==> Building $NAME (log: build.log)"
if ! xcodebuild -project ISAPlayer.xcodeproj -scheme ISAPlayer -configuration Release \
    -derivedDataPath "$DERIVED" ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
    ISA_BUNDLE_ID="$BUNDLE_ID" ISA_PRODUCT_NAME="$NAME" \
    CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" build > build.log 2>&1; then
  grep -E "error:" build.log | head -20
  echo "BUILD FAILED - see build.log" >&2
  exit 1
fi
APP="$DERIVED/Build/Products/Release/$NAME.app"
if [[ $BUNDLE_ID == com.isaplayer.scenesbeta ]]; then
  # The Beta opens no film by itself: without document types and links Finder never offers it, and defaults stay as they are.
  for k in CFBundleDocumentTypes CFBundleURLTypes NSServices; do plutil -remove $k "$APP/Contents/Info.plist" 2>/dev/null || true; done
  codesign --force --sign - --preserve-metadata=entitlements,flags "$APP" 2>> build.log
fi
echo "==> Built: $APP"
# Keep the build copy out of Finder's "Open With" (only /Applications should be listed).
zsh "${0:A:h}/tools/unregister.sh" "$APP"

if (( INSTALL )); then
  rm -rf "/Applications/$NAME.app"
  ditto "$APP" "/Applications/$NAME.app"
  # The copy keeps the build folder's old date, and with that Finder keeps showing the icon it has cached.
  touch "/Applications/$NAME.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$NAME.app" || true
  echo "==> Installed to /Applications/$NAME.app"
  if pgrep -f "/Applications/$NAME.app/Contents/MacOS" > /dev/null; then
    echo "    $NAME is open: the new version starts the next time you open it."
  fi
fi
