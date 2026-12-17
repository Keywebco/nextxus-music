#!/usr/bin/env bash
# compress-compare.sh — Next-Xus Federation video compression study (our own method, modeled on the
# side-by-side idea of nanocodec, built only with ffmpeg + open codecs; no nanocodec code is used).
#
# Usage:  tools/compress-compare.sh SOURCE.(mkv|mp4) OUTDIR [LADDER]
#   SOURCE  the exact master the versions are measured against (ideally the lossless render)
#   OUTDIR  where the versions, results.csv and results.md go
#   LADDER  optional: "full" (default, 9 versions) or "quick" (5 versions, for long videos)
#   REUSE=1 (env) keeps encodes already in OUTDIR and only re-measures them
# Needs: ffmpeg with libx264, libvpx-vp9, libsvtav1 and the psnr/ssim filters, ffprobe, awk.
set -euo pipefail
SRC="$1"; OUT="$2"; LADDER="${3:-full}"
mkdir -p "$OUT"
calc(){ awk "BEGIN{ printf \"$1\", $2 }" ; }   # calc FORMAT EXPR  (awk instead of bc)
THREADS="${THREADS:-8}"
# Audio is encoded the same way for every version so only the video differs.
A_MP4=(-c:a aac -b:a 160k)
A_WEBM=(-c:a libopus -b:a 128k)
# ---- the ladder: one fixed, recorded command per version ----
NAME=(); EXT=(); ARGS=()
add(){ NAME+=("$1"); EXT+=("$2"); ARGS+=("$3"); }
X264="-c:v libx264 -preset slow -pix_fmt yuv420p -movflags +faststart -crf"
VP9="-c:v libvpx-vp9 -b:v 0 -deadline good -cpu-used 4 -row-mt 1 -pix_fmt yuv420p -crf"
AV1="-c:v libsvtav1 -preset 8 -pix_fmt yuv420p -movflags +faststart -crf"
if [ "$LADDER" = quick ]; then
  add h264-crf23 mp4 "$X264 23"; add h264-crf27 mp4 "$X264 27"
  add vp9-crf36 webm "$VP9 36"
  add av1-crf34 mp4 "$AV1 34";   add av1-crf40 mp4 "$AV1 40"
else
  add h264-crf20 mp4 "$X264 20"; add h264-crf23 mp4 "$X264 23"; add h264-crf26 mp4 "$X264 26"; add h264-crf29 mp4 "$X264 29"
  add vp9-crf32 webm "$VP9 32";  add vp9-crf38 webm "$VP9 38"
  add av1-crf30 mp4 "$AV1 30";   add av1-crf36 mp4 "$AV1 36";   add av1-crf42 mp4 "$AV1 42"
fi
SRC_BYTES=$(stat -c %s "$SRC")
FPS=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of csv=p=0 "$SRC")
PREV="$OUT/results.csv.prev"; [ -f "$OUT/results.csv" ] && cp "$OUT/results.csv" "$PREV" || : > "$PREV"
echo "name,bytes,mb,video_kbps,psnr_y,psnr_avg,ssim,encode_s,command" > "$OUT/results.csv"
for i in "${!NAME[@]}"; do
  n="${NAME[$i]}"; e="${EXT[$i]}"; f="$OUT/$n.$e"
  if [ "$e" = webm ]; then AUD=("${A_WEBM[@]}"); AB=128000; else AUD=("${A_MP4[@]}"); AB=160000; fi
  cmd="ffmpeg -i SOURCE -fps_mode passthrough ${ARGS[$i]} ${AUD[*]} $n.$e"
  if [ "${REUSE:-0}" = 1 ] && [ -s "$f" ] && grep -q "^$n," "$PREV"; then
    enc=$(grep "^$n," "$PREV" | cut -d, -f8)        # REUSE=1: keep an existing encode, re-measure only
  else
    t0=$(date +%s.%N)
    # shellcheck disable=SC2086
    ffmpeg -loglevel error -y -threads "$THREADS" -i "$SRC" -fps_mode passthrough ${ARGS[$i]} "${AUD[@]}" "$f"
    t1=$(date +%s.%N); enc=$(calc %.0f "$t1 - $t0")
  fi
  bytes=$(stat -c %s "$f")
  dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f")
  vk=$(calc %.0f "(($bytes*8/$dur) - $AB)/1000")       # video kb/s = total minus the fixed audio
  # Measure against the exact source, frame by frame: both streams are put on the same clock
  # (start at 0, resampled to the source frame rate) so container timestamp rounding (WebM/MKV use
  # 1 ms ticks) can never pair the wrong frames. Then PSNR (luma + average) and SSIM.
  m=$(ffmpeg -hide_banner -nostats -threads "$THREADS" -i "$f" -i "$SRC" -lavfi \
     "[0:v]setpts=PTS-STARTPTS,fps=$FPS,split[a0][a1];[1:v]setpts=PTS-STARTPTS,fps=$FPS,split[b0][b1];[a0][b0]psnr;[a1][b1]ssim" -f null - 2>&1)
  py=$(echo "$m" | grep -o 'PSNR y:[0-9.inf]*' | tail -1 | cut -d: -f2)
  pa=$(echo "$m" | grep -o 'average:[0-9.inf]*' | tail -1 | cut -d: -f2)
  ss=$(echo "$m" | grep -o 'All:[0-9.]*' | tail -1 | cut -d: -f2)
  mb=$(calc %.1f "$bytes/1000000")
  echo "$n,$bytes,$mb,$vk,$py,$pa,$ss,$enc,\"$cmd\"" >> "$OUT/results.csv"
  echo "$n  $mb MB  $vk kb/s  PSNR-Y $py  PSNR $pa  SSIM $ss  encode ${enc}s"
done
{ echo "| version | size (MB) | video kb/s | PSNR avg (dB) | PSNR Y (dB) | SSIM | encode (s) |"
  echo "|---|---:|---:|---:|---:|---:|---:|"
  tail -n +2 "$OUT/results.csv" | awk -F',' '{printf "| %s | %s | %s | %s | %s | %s | %s |\n",$1,$3,$4,$6,$5,$7,$8}'
  echo; echo "Source: $(basename "$SRC"), $SRC_BYTES bytes"
} > "$OUT/results.md"
cat "$OUT/results.md"
