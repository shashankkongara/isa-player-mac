#!/bin/zsh
# Build ISA Player (Release, Apple Silicon, ad-hoc signed).
#   zsh isa-build/build.sh                    build.noindex/Build/Products/Release/ISA Player.app
#   zsh isa-build/build.sh --install          also copy it to /Applications. An open ISA Player keeps
#                                             running the old version; the new one starts next launch.
#   zsh isa-build/build.sh --beta [--install] a separate "ISA Player Beta" app (own bundle id, settings,
#                                             caches, Keychain entries and build folder) for trying
#                                             features. It never touches ISA Player.
# Output goes to build.noindex/ so Spotlight doesn't list build copies next to installed apps.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

NAME="ISA Player"; BUNDLE_ID=com.isaplayer.app; DERIVED=build.noindex; INSTALL=0
for arg in "$@"; do
  case $arg in
    --install) INSTALL=1 ;;
    --beta) NAME="ISA Player Beta"; BUNDLE_ID=com.isaplayer.beta; DERIVED=${ISA_BETA_DERIVED:-build-beta.noindex} ;;
    *) echo "unknown option $arg" >&2; exit 2 ;;
  esac
done

if [[ ! -f deps/lib/libplacebo.387.dylib ]]; then
  echo "The engine isn't set up yet - run: zsh isa-build/setup.sh" >&2
  exit 1
fi

echo "==> Building $NAME (log: build.log)"
if ! xcodebuild -project iina.xcodeproj -scheme iina -configuration Release \
    -derivedDataPath "$DERIVED" ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
    ISA_BUNDLE_ID="$BUNDLE_ID" ISA_PRODUCT_NAME="$NAME" \
    CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" build > build.log 2>&1; then
  grep -E "error:" build.log | head -20
  echo "BUILD FAILED - see build.log" >&2
  exit 1
fi
APP="$DERIVED/Build/Products/Release/$NAME.app"
echo "==> Built: $APP"

if (( INSTALL )); then
  rm -rf "/Applications/$NAME.app"
  ditto "$APP" "/Applications/$NAME.app"
  echo "==> Installed to /Applications/$NAME.app"
  if pgrep -f "/Applications/$NAME.app/Contents/MacOS" > /dev/null; then
    echo "    $NAME is open: the new version starts the next time you open it."
  fi
fi
