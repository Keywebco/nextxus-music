#!/usr/bin/env bash
# side-by-side.sh — one still: the exact source frame (left) next to the same frame of a compressed
# version (right), with a 2x zoom of the lyric line underneath, so text sharpness can be judged by eye.
# Usage: tools/side-by-side.sh SOURCE VERSION SECONDS OUT.png "label for the version" ["label for the source"]
#   The source label defaults to "SOURCE (lossless master)"; pass "SOURCE (published MP4)" when the source is a published MP4.
set -euo pipefail
SRC="$1"; VER="$2"; T="$3"; OUT="$4"; LABEL="$5"; SRCLABEL="${6:-SOURCE (lossless master)}"
FONT="${FONT:-/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf}"
ffmpeg -loglevel error -y -ss "$T" -i "$SRC" -ss "$T" -i "$VER" -filter_complex "
[0:v]scale=1280:720,split[s][sz];[1:v]scale=1280:720,split[v][vz];
[s]drawtext=fontfile=$FONT:text='$SRCLABEL':x=20:y=20:fontsize=30:fontcolor=white:box=1:boxcolor=black@0.6:boxborderw=8[sl];
[v]drawtext=fontfile=$FONT:text='$LABEL':x=20:y=20:fontsize=30:fontcolor=white:box=1:boxcolor=black@0.6:boxborderw=8[vl];
[sz]crop=640:180:320:500,scale=1280:360:flags=neighbor[sz2];[vz]crop=640:180:320:500,scale=1280:360:flags=neighbor[vz2];
[sl][vl]hstack[top];[sz2][vz2]hstack[bot];[top][bot]vstack" -frames:v 1 "$OUT"
echo "$OUT"
