#!/bin/zsh
# Download what the app bundles besides its libraries: yt-dlp and three plugins, from their GitHub releases.
#
# The plugins are fixed versions with checksums. yt-dlp is always the newest: it has to keep up with the
# web sites it reads. Files that are already there are kept (delete deps/executable/youtube-dl to update it).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
log() { print -P "%F{cyan}==> $*%f"; }
die() { print -P "%F{red}error: $*%f" >&2; exit 1; }
get() { curl -fsSL --retry 3 --retry-delay 3 -o $2.part $1 || die "download failed: $1"; }

PLUGINS=$ROOT/deps/plugins YTDLP=$ROOT/deps/executable/youtube-dl
mkdir -p $PLUGINS ${YTDLP:h}

if [[ ! -x $YTDLP ]]; then
  log "Downloading yt-dlp"
  get https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos $YTDLP
  chmod +x $YTDLP.part; mv $YTDLP.part $YTDLP
fi

plugin() { # <repo> <version> <file name without version> <sha256>
  local file=$PLUGINS/$3-$2.iinaplgz
  [[ -f $file && $(shasum -a 256 $file | cut -d' ' -f1) == $4 ]] && return
  log "Downloading ${file:t}"
  get https://github.com/iina/$1/releases/download/v$2/${file:t} $file
  [[ $(shasum -a 256 $file.part | cut -d' ' -f1) == $4 ]] || die "checksum mismatch for ${file:t}"
  mv $file.part $file
}
plugin plugin-online-media 0.9.10 iina-plugin-ytdl       9929fc5432323cc8a436ee8f88edbc6c557e657ff00f34cc0770eb5b2887cc52
plugin plugin-userscript   0.9.3  iina-plugin-userscript c519215cdaa3cbd2624c75580aa63239e74b522cb031ac7f1d1f3bbc0cc52d31
plugin plugin-opensub      0.9.6  iina-plugin-opensub    87cf7990e5126893b8a55508dcadc2a3dfb090f98b98bc3fb5366bd4f719ebcb
