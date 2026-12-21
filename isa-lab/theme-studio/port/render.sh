#!/bin/zsh
# The app's own Swift theme code, drawn offscreen (no window, no player). Needs Xcode's swiftc.
#   render.sh bar <out.png> <scale> <theme:layout:control:seconds[:effect]>…   env W, H: size in points (LG: W=3008 H=460)
#   render.sh page <out.png> <width> <gr|dd|none> [button titles to press…]   the Character Themes page
#   render.sh controls <out.png>                                               standard buttons, sliders, switches in the skin
set -e; P=${0:A:h}; O=$P/../out; what=$1; out=${2:a}; shift 2
mkdir -p $O ${out:h}; cd $P/../../../ISAPlayer
C=(ISAThemeModel.swift ISAThemeEngine.swift ISAThemeCanvas.swift ISAThemeView.swift ISAThemeShader.swift ISAThemeTables.swift ISABarFace.swift ISABarParts.swift ISABarSlider.swift ISABarDesign.swift)
case $what in
bar) swiftc -O -o $O/bar $P/bar/main.swift $P/stub.swift $C;;
controls) swiftc -O -o $O/controls $P/controls/main.swift $P/stub.swift $C ISASkin.swift;;
page) (echo "import Cocoa"; sed -n '/^final class ISABarActionSlider/,$p' SettingsPageBar.swift) > $O/acts.swift
  swiftc -O -o $O/page $P/studio/main.swift $O/acts.swift $P/stub.swift $C ISAThemeStudio.swift ISASkin.swift ISABarPicture.swift;;
*) echo "render.sh bar|page|controls …" >&2; exit 2;;
esac
$O/$what $out "$@"
