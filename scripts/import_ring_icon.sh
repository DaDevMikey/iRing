#!/usr/bin/env bash
set -euo pipefail

source_apk="${1:-$HOME/Downloads/personal-repos/iRing/artifacts/apk/ringplugin.apk}"
output="$(dirname "$0")/../Resources/AppIcon.png"

if ! command -v convert >/dev/null 2>&1; then
  echo "ImageMagick (convert) is required." >&2
  exit 1
fi
if [[ ! -f "$source_apk" ]]; then
  echo "Ring Manager APK not found: $source_apk" >&2
  echo "Pass its path as the first argument." >&2
  exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
unzip -q "$source_apk" 'res/pW.webp' 'res/zZ.webp' -d "$tmp_dir"
convert "$tmp_dir/res/pW.webp" -resize 1024x1024 -background '#17181a' -alpha remove -alpha off "$output"
convert "$tmp_dir/res/pW.webp" -resize 1024x1024 -background '#17181a' -alpha remove -alpha off "$(dirname "$0")/../Resources/RingTitaniumBlack.png"
convert "$tmp_dir/res/zZ.webp" -resize 1024x1024 -background white -alpha remove -alpha off "$(dirname "$0")/../Resources/RingTitaniumSilver.png"
echo "Wrote $output"
