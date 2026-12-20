#!/bin/zsh
# Removes build and test copies of ISA Player from Launch Services, so Finder's "Open With" and
# Spotlight show only /Applications/ISA Player.app. Launching or building an .app registers it;
# every tool that opens a test copy calls this when it finishes. Unregistering never deletes files.
#   zsh unregister.sh <app>…     one or more copies
#   zsh unregister.sh --beta     the installed Beta
#   zsh unregister.sh --all      every registered copy outside /Applications (also stale paths)
LS=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
if [[ $1 == --beta ]]; then
  $LS -u "/Applications/ISA Player Beta.app" 2>/dev/null
  exit 0
fi
if [[ $1 == --all ]]; then
  $LS -dump 2>/dev/null | sed -nE 's/^path: +(.*\/ISA Player( Beta)?\.app) \(0x[0-9a-f]+\)$/\1/p' | sort -u |
    grep -v '^/Applications/' | while IFS= read -r p; do $LS -u "$p" 2>/dev/null; done
  exit 0
fi
for app in "$@"; do
  [[ $app == /Applications/* ]] && continue
  $LS -u "$app" 2>/dev/null
done
exit 0
