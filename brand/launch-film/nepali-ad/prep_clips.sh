#!/bin/bash
# Builds clips/<name>.mp4 (1188x2112 @ 30 fps, 6 s, no audio) from the Pexels originals listed in clips.txt.
# Columns: name, source, start (s), horizontal focus (0 = left, 1 = right), orientation (land | vert).
# Originals: https://www.pexels.com/download/video/<id>/ saved as raw/<file> (see CREDITS.md).
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p clips
grep -v '^#' clips.txt | while read -r name src start focus orient; do
  [ -z "$name" ] && continue
  if [ "$orient" = "land" ]; then
    vf="scale=-2:2112,crop=1188:2112:(iw-1188)*$focus:0,fps=30"
  else
    vf="scale=1188:2112:force_original_aspect_ratio=increase,crop=1188:2112:(iw-1188)*$focus:(ih-2112)/2,fps=30"
  fi
  ffmpeg -v error -y -ss "$start" -i "$src" -t 6 -an -vf "$vf" -c:v libx264 -preset fast -crf 16 -pix_fmt yuv420p "clips/$name.mp4" </dev/null
  echo "clips/$name.mp4"
done
