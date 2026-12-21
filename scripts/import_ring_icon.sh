#!/usr/bin/env bash
set -euo pipefail

source_apk="${1:-$HOME/Downloads/personal-repos/iRing/artifacts/apk/ringplugin.apk}"
output="$(dirname "$0")/../Resources/AppIcon.png"
black_output="$(dirname "$0")/../Resources/RingTitaniumBlack.png"
silver_output="$(dirname "$0")/../Resources/RingTitaniumSilver.png"

if ! command -v convert >/dev/null 2>&1; then
  echo "ImageMagick (convert) is required." >&2
  exit 1
fi
if [[ ! -f "$source_apk" ]]; then
  echo "Source asset or Ring Manager APK not found: $source_apk" >&2
  echo "Pass its path as the first argument." >&2
  exit 1
fi

if file -b "$source_apk" | grep -q "PNG image"; then
  convert "$source_apk" -resize 1024x1024 -gravity center -background none -extent 1024x1024 "$output"
  convert "$source_apk" -resize 1024x1024 -gravity center -background none -extent 1024x1024 "$black_output"
  echo "Imported GalaxyZeroRendr PNG: $source_apk"
  echo "Wrote $output and $black_output"
  exit 0
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
unzip -q "$source_apk" 'res/pW.webp' 'res/zZ.webp' -d "$tmp_dir"
convert "$tmp_dir/res/pW.webp" -resize 1024x1024 -background '#17181a' -alpha remove -alpha off "$output"
convert "$tmp_dir/res/pW.webp" -resize 1024x1024 -background '#17181a' -alpha remove -alpha off "$black_output"
convert "$tmp_dir/res/zZ.webp" -resize 1024x1024 -background white -alpha remove -alpha off "$silver_output"
echo "Wrote $output"
