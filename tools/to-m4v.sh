#!/usr/bin/env bash
# Convert videos to .m4v that the iPod touch 4G plays smoothly in hardware:
# H.264 Main profile, level 3.1, up to 1280x720, 30 fps, AAC stereo 160 kbps.
#
# Usage:
#   tools/to-m4v.sh clip.mov other.mp4 ...        # writes clip.m4v, other.m4v next to the originals
#   tools/to-m4v.sh -o ~/ipod-videos ~/Videos/*   # writes into another folder
#
# Then add the .m4v files to iMazing (or iTunes) and set their kind to "Music Video",
# so they show up under Music Videos in the app instead of Apple's Videos app.
set -euo pipefail

outdir=""
if [[ "${1:-}" == "-o" ]]; then
    outdir="${2:?-o needs a folder}"
    shift 2
    mkdir -p "$outdir"
fi
if [[ $# -eq 0 ]]; then
    sed -n '2,10p' "$0"
    exit 1
fi
command -v ffmpeg >/dev/null || { echo "ffmpeg not found (install it with your package manager)" >&2; exit 1; }

for in in "$@"; do
    [[ -f "$in" ]] || { echo "skip: $in (not a file)" >&2; continue; }
    base="$(basename "${in%.*}")"
    dir="${outdir:-$(dirname "$in")}"
    out="$dir/$base.m4v"
    if [[ "$(realpath -m "$in")" == "$(realpath -m "$out")" ]]; then
        out="$dir/$base.ipod.m4v"
    fi
    echo "→ $out"
    ffmpeg -hide_banner -loglevel warning -stats -y -i "$in" \
        -map 0:v:0 -map 0:a:0? \
        -c:v libx264 -profile:v main -level:v 3.1 -preset slow -crf 20 \
        -maxrate 2500k -bufsize 5000k -pix_fmt yuv420p \
        -vf "scale='min(1280,iw)':'min(720,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2,fps=fps='min(30,source_fps)'" \
        -c:a aac -b:a 160k -ac 2 -ar 44100 \
        -map_metadata 0 -movflags +faststart \
        "$out"
done
