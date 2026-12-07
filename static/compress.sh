#!/usr/bin/env bash
set -euo pipefail

# 25 MB in bytes (decimal megabytes; use 26214400 for 25 MiB)
MAX_BYTES=25000000

# Process .jpg, .jpeg, and .mp4 files safely even with spaces/newlines in names
while IFS= read -r -d '' file; do
  size=$(stat -c%s "$file" 2>/dev/null || stat -f%z "$file")

  if [ "$size" -le "$MAX_BYTES" ]; then
    continue
  fi

  ext="${file##*.}"
  ext_lower=$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')
  tmp_out="${file%.*}.tmp.$ext_lower"

  echo "Compressing ($size bytes): $file"

  if [ "$ext_lower" = "jpg" ] || [ "$ext_lower" = "jpeg" ]; then
    # Re-encode JPEG at quality 80 (ffmpeg -q:v scale is 2-31; lower = higher quality)
    ffmpeg -hide_banner -loglevel error -y -i "$file" -q:v 6 "$tmp_out"
  elif [ "$ext_lower" = "mp4" ]; then
    # Re-encode video with H.264 (CRF 24) and copy audio stream
    ffmpeg -hide_banner -loglevel error -y -i "$file" \
      -c:v libx264 -crf 24 -preset medium \
      -c:a copy \
      -movflags +faststart \
      "$tmp_out"
  else
    continue
  fi

  # Only replace original if compression succeeded and reduced file size
  if [ -s "$tmp_out" ]; then
    new_size=$(stat -c%s "$tmp_out" 2>/dev/null || stat -f%z "$tmp_out")
    if [ "$new_size" -lt "$size" ]; then
      mv "$tmp_out" "$file"
      echo "Done: $file ($size -> $new_size bytes)"
    else
      rm -f "$tmp_out"
      echo "Skipped replacement (not smaller): $file"
    fi
  else
    rm -f "$tmp_out"
    echo "Failed to compress: $file" >&2
  fi

done < <(find . -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.mp4" \) -print0)
