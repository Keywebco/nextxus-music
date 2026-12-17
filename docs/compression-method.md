# Next-Xus Federation video compression method

Written December 17, 2026 by the Chief of Staff, at Roger Keyserling's request:
"make it as they design it off your comprehension of their design. Write down the way you did it. We'll just make our own."

## Idea (what we took from the design, and what we did not)

nanocodec (https://cribbinsb.github.io/nanocodec/) is a browser playground: you drop in a video, it encodes it
several ways, and shows the results side by side with quality and size so you can pick the smallest one that still
looks right. We copied only that **idea**. We did not use, copy or ship any nanocodec code (it is labeled
experimental and grants no patent license). Everything below runs on our own box with open-source tools:

- **ffmpeg / ffprobe** with the open encoders **libx264** (H.264), **libvpx-vp9** (VP9) and **libsvtav1** (AV1, SVT-AV1)
- ffmpeg's **psnr** and **ssim** filters for measurement (VMAF is not built into this ffmpeg, so it is not used)
- bash + awk for the tables

## Steps

1. **Start from the best master you have.** For a new lyric video we render the master *losslessly*
   (H.264 QP 0 + FLAC audio in MKV) so every version is measured against the true picture, not against an
   already-compressed copy. If only a published MP4 exists (the two earlier lyric videos), that file is the source,
   and the numbers then measure *extra* loss on top of the published file.
2. **Encode a ladder**: H.264, VP9 and AV1, each at a few CRF values, one fixed command per version
   (listed below). Audio is the same for every version (AAC 160k in MP4, Opus 128k in WebM), so only the video differs.
   The passthrough frame mode keeps every frame exactly as in the source.
3. **Measure each version against the exact source**, frame by frame: PSNR (average and luma Y, in dB, higher is
   better) and SSIM (0 to 1, higher is better). Record file size and encode time.
   Frames are paired on one clock (both streams start at 0 and are resampled to the source frame rate), because
   WebM/MKV store timestamps in 1 ms ticks and naive frame pairing can drift by one frame and give a false low
   PSNR (we hit exactly this on the VP9 files and fixed it).
4. **Look at it**: tools/side-by-side.sh puts the source frame next to the same frame of a version, with a 2x
   zoom of the lyric line underneath, so letter edges can be judged by eye.
5. **Choose** with the decision rule below and keep an H.264 MP4 for every browser.

## Commands (fixed per version)

Ladder "full" (new videos):

    ffmpeg -i SOURCE -fps_mode passthrough -c:v libx264  -preset slow -pix_fmt yuv420p -movflags +faststart -crf 20|23|26|29 -c:a aac -b:a 160k h264-crfNN.mp4
    ffmpeg -i SOURCE -fps_mode passthrough -c:v libvpx-vp9 -b:v 0 -deadline good -cpu-used 4 -row-mt 1 -pix_fmt yuv420p -crf 32|38 -c:a libopus -b:a 128k vp9-crfNN.webm
    ffmpeg -i SOURCE -fps_mode passthrough -c:v libsvtav1 -preset 8 -pix_fmt yuv420p -movflags +faststart -crf 30|36|42 -c:a aac -b:a 160k av1-crfNN.mp4

Ladder "quick" (long videos, fewer settings): H.264 crf 23 and 27, VP9 crf 36, AV1 crf 34 and 40.

Measurement:

    ffmpeg -i VERSION -i SOURCE -lavfi "[0:v]setpts=PTS-STARTPTS,fps=FPS,split[a0][a1];[1:v]setpts=PTS-STARTPTS,fps=FPS,split[b0][b1];[a0][b0]psnr;[a1][b1]ssim" -f null -

Run the whole study with one command (writes every version, results.csv and results.md):

    tools/compress-compare.sh SOURCE.mkv OUTDIR [full|quick]
    REUSE=1 tools/compress-compare.sh SOURCE OUTDIR   # keep encodes already in OUTDIR, only re-measure
    tools/side-by-side.sh SOURCE VERSION SECONDS OUT.png "label"

## Decision rule

- A version is **visually clean** when PSNR (average) is **at least 40 dB** and SSIM is **at least 0.98**, and the
  side-by-side zoom shows the lyric letters with sharp edges and no blocking or banding around the glow.
- Among the clean versions, take the **smallest**.
- **Compatibility:** an **H.264 MP4 must always be kept** as the fallback, because every browser plays H.264.
  If the smallest clean version is AV1, the player uses AV1 only when the browser reports
  canPlayType('video/mp4; codecs="av01.0.05M.08"') === "probably", and switches to the H.264 MP4 if the AV1 file
  fails to load (player.html, lyricSrc(); AV1 copies are listed in window.LYRIC_AV1_BY_FILE in lyric-videos.js).
  VP9 (WebM) is measured for comparison but is not used in the player.
- Replacing an already-published video needs the normal review (Rule 9) and is not done by this method alone.

## Results, December 17, 2026

### New video: "The Earth Looks Right" lyric video (3:43, 1280x720, 30 fps)

Source: lossless master, 2,150,336,927 bytes. The plain render (the old settings, x264 veryfast crf 22) was 69.2 MB.

| version | size (MB) | video kb/s | PSNR avg (dB) | PSNR Y (dB) | SSIM | encode (s) |
|---|---:|---:|---:|---:|---:|---:|
| h264-crf20 | 91.2 | 3110 | 44.27 | 43.60 | 0.989952 | 81 |
| h264-crf23 | 64.9 | 2168 | 42.49 | 41.81 | 0.986403 | 76 |
| h264-crf26 | 47.2 | 1531 | 40.65 | 39.92 | 0.981267 | 60 |
| h264-crf29 | 35.1 | 1099 | 38.78 | 37.95 | 0.974111 | 64 |
| vp9-crf32 | 70.2 | 2387 | 43.09 | 42.47 | 0.985919 | 167 |
| vp9-crf38 | 46.8 | 1550 | 41.08 | 40.41 | 0.980148 | 162 |
| av1-crf30 | 58.7 | 1942 | 44.15 | 43.51 | 0.988668 | 74 |
| av1-crf36 | 40.6 | 1297 | 42.62 | 41.91 | 0.985192 | 71 |
| av1-crf42 | 29.4 | 892 | 41.17 | 40.40 | 0.980959 | 68 |

Chosen: **AV1 crf 42, 29.4 MB** (41.17 dB, SSIM 0.981) for browsers that play AV1, and **H.264 crf 26, 47.2 MB**
(40.65 dB, SSIM 0.981) as the fallback for every browser. H.264 crf 29 (35.1 MB) was rejected: 38.78 dB is under 40 dB.
Against the plain 69.2 MB render, the fallback is 32% smaller and the AV1 copy 58% smaller.

### Existing video: "Next-Xus" lyric video (published, 86,165,985 bytes = 86.2 MB). Report only, not replaced

Source: the published MP4 itself, so the numbers measure extra loss on top of it.

| version | size (MB) | video kb/s | PSNR avg (dB) | PSNR Y (dB) | SSIM | encode (s) |
|---|---:|---:|---:|---:|---:|---:|
| h264-crf23 | 76.7 | 2131 | 43.83 | 42.86 | 0.992006 | 77 |
| h264-crf27 | 52.4 | 1405 | 40.69 | 39.65 | 0.985659 | 67 |
| vp9-crf36 | 66.3 | 1852 | 41.71 | 40.95 | 0.985148 | 205 |
| av1-crf34 | 58.9 | 1599 | 42.89 | 42.22 | 0.988015 | 83 |
| av1-crf40 | 41.2 | 1071 | 41.42 | 40.68 | 0.984415 | 89 |

Smallest clean: **AV1 crf 40, 41.2 MB** (41.42 dB), 52% smaller. Smallest clean H.264: **crf 27, 52.4 MB** (40.69 dB), 39% smaller.

### Existing video: "Next-Xus Gate Directives" lyric video (published, 101,786,284 bytes = 101.8 MB). Report only, not replaced

Source: the published MP4 itself.

| version | size (MB) | video kb/s | PSNR avg (dB) | PSNR Y (dB) | SSIM | encode (s) |
|---|---:|---:|---:|---:|---:|---:|
| h264-crf23 | 91.2 | 2177 | 44.22 | 43.32 | 0.991888 | 91 |
| h264-crf27 | 62.9 | 1453 | 41.07 | 40.09 | 0.985446 | 88 |
| vp9-crf36 | 77.1 | 1850 | 41.99 | 41.31 | 0.984525 | 240 |
| av1-crf34 | 70.5 | 1647 | 43.48 | 42.95 | 0.987892 | 103 |
| av1-crf40 | 49.5 | 1110 | 41.95 | 41.35 | 0.984231 | 108 |

Smallest clean: **AV1 crf 40, 49.5 MB** (41.95 dB), 51% smaller. Smallest clean H.264: **crf 27, 62.9 MB** (41.07 dB), 38% smaller.

Encode times were measured on the Federation build box (8 CPU threads), one encode at a time.

## How the new lyric video was made

- Song: "The Earth Looks Right" (Roger Keyserling), from the Drive folder "MUSIC CENTER - my picks"
  (The_Earth_Looks_Right_VoicesAI_160237_04112026.mp3). It was not in the player; the other unpublished songs in
  that folder are love songs, and this one is about space and the Earth.
- Words: no written lyrics were found in Drive at first, so the vocals were separated (Demucs htdemucs) and
  transcribed with word timestamps (faster-whisper medium). Every line was checked against the transcription on the
  separated vocals and on the full mix, and aligned to the singing. 34 lines, all matched.
- Lyric re-check (Dec 17, about 10:00 AM CT): the MP3 carries written lyrics in its ID3 lyrics-eng tag. Compared word by
  word with the captions, it differs in 6 places. Each was re-transcribed from short windows of the separated vocals
  and the full mix with faster-whisper large-v3. Captions follow what is sung; where the singing is ambiguous, the
  tag text is used.
  - "The Earth looks right" is sung twice after the first chorus (about 63 s and 71 s); shown twice.
  - "coast fall" (about 104 s): large-v3 hears "fall" on vocals and mix. Kept "fall".
  - "a minute's stretch" (about 108 s): large-v3 hears "a minute's". Kept "a minute's stretch".
  - "Go, go, little capsule" (about 113 s): large-v3 hears two "go". Kept "Go, go".
  - "wide and calm" (about 151 s): unclear (medium hears "calm", large-v3 gives no clear word). Changed to the tag
    text "wide and kind", which rhymes with "unwind".
  - "The small blue world" (about 200 s): large-v3 hears "a small" on the vocals. Changed to "A small blue world",
    which is also the tag text.
  The video was re-rendered and the H.264 crf 26 and AV1 crf 42 copies re-encoded with the same commands; the other
  rows of the table above are from the first render, before this two-line caption change.
- Picture: the same renderer and look as the Next-Xus and Gate Directives lyric videos (PR #30): big words with a
  dark band, varied backgrounds from Roger's own branded art (crest, Ring of 12, eye ring, purple ring, Agent Zero,
  Human Codex lightning title, golden book, lightning tree, ring portal, logo video), the Federation dragons, and
  code-drawn tunnels, spirals and equalizers. No human dancers.

## Credits

- ffmpeg (FFmpeg project, LGPL/GPL), x264, libvpx (VP9), SVT-AV1: open-source encoders.
- nanocodec by its author: credited only as the inspiration for the side-by-side comparison idea. No code used.
- Demucs (Meta) and faster-whisper (SYSTRAN) for the lyric transcription.
