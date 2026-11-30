#!/bin/zsh
# Cut bake-off test clips: Japanese audio (16 kHz mono WAV) + Netflix Japanese and English subtitles
# for the same window. Usage: zsh make_clips.sh
set -euo pipefail
FF=${FFMPEG:-$HOME/Library/Python/3.9/lib/python/site-packages/imageio_ffmpeg/binaries/ffmpeg-macos-aarch64-v7.1}
SRC="$HOME/ISA Mount"
OUT=$(cd "$(dirname "$0")" && pwd)/clips
mkdir -p "$OUT"
clip() { # name episode-file start(s) length(s) ja-sub-index en-sub-index
  local name=$1 file="$SRC/$2" ss=$3 len=$4 ja=$5 en=$6
  print "==> $name ($ss s + $len s)"
  # -ss before -i: fast seek; timestamps of the outputs start at 0
  "$FF" -hide_banner -loglevel error -y -ss $ss -t $len -i "$file" \
    -map 0:a:0 -ac 1 -ar 16000 -c:a pcm_s16le "$OUT/$name.wav" \
    -map 0:$ja "$OUT/$name.ja.srt" \
    -map 0:$en "$OUT/$name.en.srt"
}
clip e01 "S.And.X.S01E01.2026.2160p.4K.NF.WEB-DL.ENG-JPN.DDP5.1.H.265.HHWEB.mkv" 600 300 5 13
clip e02 "S.And.X.S01E02.2026.2160p.4K.NF.WEB-DL.ENG-JPN.DDP5.1.H.265.HHWEB.mkv" 1200 300 5 13
clip e03 "S.And.X.S01E03.2026.2160p.4K.NF.WEB-DL.ENG-JPN.DDP5.1.H.265.HHWEB.mkv" 900 300 5 13
ls -la "$OUT"
