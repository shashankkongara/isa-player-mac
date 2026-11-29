#!/bin/zsh
# Build ISA Player (Release, Apple Silicon, ad-hoc signed).
#   zsh isa-build/build.sh            build into build.noindex/Build/Products/Release/ISA Player.app
#   zsh isa-build/build.sh --install  also copy it to /Applications. An open ISA Player keeps running
#                                     the old version; the new one starts the next time it's opened.
# Output goes to build.noindex/ so Spotlight doesn't list the build copy next to the installed app.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

if [[ ! -f deps/lib/libplacebo.387.dylib ]]; then
  echo "The engine isn't set up yet - run: zsh isa-build/setup.sh" >&2
  exit 1
fi

echo "==> Building (log: build.log)"
if ! xcodebuild -project iina.xcodeproj -scheme iina -configuration Release \
    -derivedDataPath build.noindex ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
    CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" build > build.log 2>&1; then
  grep -E "error:" build.log | head -20
  echo "BUILD FAILED - see build.log" >&2
  exit 1
fi
APP="build.noindex/Build/Products/Release/ISA Player.app"
echo "==> Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  rm -rf "/Applications/ISA Player.app"
  ditto "$APP" "/Applications/ISA Player.app"
  echo "==> Installed to /Applications/ISA Player.app"
  if pgrep -f "/Applications/ISA Player.app/Contents/MacOS" > /dev/null; then
    echo "    ISA Player is open: the new version starts the next time you open it."
  fi
fi
