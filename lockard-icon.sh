#!/usr/bin/env bash
set -euo pipefail

# prefer magick (ImageMagick v7), fall back to convert
IM_CMD=""
if command -v magick >/dev/null 2>&1; then
  IM_CMD="magick"
elif command -v convert >/dev/null 2>&1; then
  IM_CMD="convert"
else
  echo "✗ ImageMagick not found (magick/convert)"
  exit 1
fi

CUSTOM_ICON=""

# Try WSL Windows Downloads for current user
WIN_DL="/mnt/c/Users/${USER}/Downloads"
if [ -d "$WIN_DL" ]; then
  for ext in png jpg jpeg svg PNG JPG JPEG SVG; do
    if [ -f "$WIN_DL/lockard-llc-icon.$ext" ]; then
      CUSTOM_ICON="$WIN_DL/lockard-llc-icon.$ext"
      break
    fi
  done
fi

# Check current dir and $HOME/Downloads
if [ -z "$CUSTOM_ICON" ]; then
  for dir in . "$HOME/Downloads"; do
    for ext in png jpg jpeg svg PNG JPG JPEG SVG; do
      if [ -f "$dir/custom-icon.$ext" ]; then
        CUSTOM_ICON="$dir/custom-icon.$ext"
        break 2
      fi
    done
  done
fi

if [ -n "$CUSTOM_ICON" ]; then
  echo "✓ Using custom icon: $CUSTOM_ICON"
  # use magick or convert depending on IM_CMD
  $IM_CMD "$CUSTOM_ICON" -define icon:auto-resize="256,128,64,48,32,16" lockard-llc.ico
else
  echo "Creating Lockard LLC branded icon"
  $IM_CMD -size 256x256 xc:"#0084FF" \
    -fill white -gravity center \
    -pointsize 28 -annotate +0-10 "Lockard" \
    -pointsize 18 -annotate +0+15 "LLC" \
    -stroke white -strokewidth 2 \
    -fill none -draw "roundrectangle 40,40 216,216 20,20" \
    lockard-llc.ico
fi

if [ -f "lockard-llc.ico" ]; then
  echo "✓ Icon created successfully: lockard-llc.ico"
  ls -lh lockard-llc.ico
else
  echo "✗ Failed to create icon"
  exit 1
fi
