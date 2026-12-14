#!/bin/zsh
# Lists every user-facing text in a built ISA Player.app that still names the upstream project.
# usage: zsh isa-build/tools/brandscan.sh [path/to/ISA Player.app] [--all-languages]
# Looks in: Info.plists (app and extensions), compiled .strings, nibs, rtf/html/js resources,
# and string literals in the main executable. Prints "file: text" lines and a count.
app=${1:-"build.noindex/Build/Products/Release/ISA Player.app"}
pat='iina|colliderli|lhc\b'
n=0
scan() { # $1 label, stdin text
  local hits; hits=$(grep -Eio ".{0,50}($pat).{0,50}" | sort -u)
  [[ -n $hits ]] && { print -r -- "$hits" | sed "s|^|$1: |"; n=$((n + $(print -r -- "$hits" | wc -l))); }
}
for f in "$app"/Contents/Info.plist "$app"/Contents/PlugIns/*/Contents/Info.plist; do
  plutil -convert xml1 -o - "$f" | grep -v -E '<key>|CFBundleIdentifier|CFBundleExecutable' | scan "${f#$app/}"
done
for f in "$app"/Contents/Resources/**/*.strings(N) "$app"/Contents/PlugIns/**/*.strings(N); do
  [[ $2 != --all-languages && $f == *.lproj/* && $f != */Base.lproj/* && $f != */en.lproj/* ]] && continue
  plutil -convert json -o - "$f" 2>/dev/null | jq -r '.[]' 2>/dev/null | scan "${f#$app/}"   # values only
done
for f in "$app"/Contents/Resources/**/*.nib(N) "$app"/Contents/Resources/**/*.nib/*(N.); do
  [[ $f == *.lproj/* && $f != */Base.lproj/* && $f != */en.lproj/* ]] && continue
  # Skip Swift class names (_TtC4<Module>...), the module name and autosave / action identifiers.
  strings -a "$f" | grep -v -E '^_TtC|^IINA$|^IINA[A-Za-z]+$|^[a-zA-Z]+IINA[A-Za-z]*:?$|^iina[A-Za-z]*$' | scan "${f#$app/}"
done
for f in "$app"/Contents/Resources/**/*.(rtf|html|js|json|txt|md)(N) "$app"/Contents/PlugIns/**/*.(js|html|json)(N); do
  cat "$f" | scan "${f#$app/}"
done
strings -a "$app/Contents/MacOS/ISA Player" | grep -v -E '^_|\$s|So[A-Z]|^[A-Za-z_.]+$' | scan "MacOS/ISA Player"
print "== $n lines"
