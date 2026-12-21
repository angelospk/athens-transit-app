#!/bin/bash
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for lang in el en; do
  for type in header search; do
    size=3840,1646
    if [ "$type" = search ]; then size=1920,1280; fi
    "${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}" \
      --headless=new --user-data-dir="$tmp/chrome" --hide-scrollbars \
      --force-device-scale-factor=1 --force-color-profile=srgb --window-size="$size" \
      --virtual-time-budget=2000 --screenshot="$tmp/frame.png" "file://$PWD/creative.html?lang=$lang"
    ffmpeg -loglevel error -y -i "$tmp/frame.png" -pix_fmt rgb24 "$lang/$type-$lang.png"
  done
done
