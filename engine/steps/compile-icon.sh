#!/bin/bash
# Compiles Clair's app icon set into the two files Chromium's macOS bundle takes
# its icon from (design D3 of the redesign-app-icon-as-cabbit change).
#
#   compile-icon.sh resources/icon/AppIcon.appiconset out/
#     ->  out/Assets.car   asset catalog, compiled by actool: what macOS shows
#         out/app.icns     classic icon file with the same ten images, written by
#                          iconutil and named as Chromium's Info.plist expects
#
# The icon set must hold the ten images of a macOS app icon (16, 32, 128, 256
# and 512 pt, each at 1x and 2x), each PNG at the pixel size its entry names.
# macOS 26 and later show a bundle with only the .icns shrunk onto a grey tile
# at 16 and 32 px, so both files are needed. actool writes an .icns of its own
# with four of the ten images, which is not used.
#
# Needs Xcode's actool and iconutil.

set -euo pipefail

source_set="${1-}"
out_dir="${2-}"

die() {
  echo "compile-icon: $1" >&2
  exit 1
}

[[ -n "$source_set" && -n "$out_dir" ]] || die "usage: compile-icon.sh <AppIcon.appiconset> <out-dir>"
[[ "$(basename "$source_set")" == "AppIcon.appiconset" ]] ||
  die "the source must be named AppIcon.appiconset, the icon name Chromium's Info.plist uses: $source_set"
[[ -d "$source_set" ]] || die "icon set not found: $source_set"
contents="$source_set/Contents.json"
[[ -f "$contents" ]] || die "$source_set has no Contents.json"
plutil -convert xml1 -o /dev/null "$contents" 2>/dev/null || die "$contents is not valid JSON"

# Prints one value of image <index> in Contents.json, or nothing.
image_value() {
  plutil -extract "images.$1.$2" raw -o - "$contents" 2>/dev/null || true
}

wanted=" 16x16@1x 16x16@2x 32x32@1x 32x32@2x 128x128@1x 128x128@2x 256x256@1x 256x256@2x 512x512@1x 512x512@2x "
found=" "
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app.iconset"
index=0
while [[ -n "$(image_value "$index" size)" ]]; do
  size="$(image_value "$index" size)"
  scale="$(image_value "$index" scale)"
  filename="$(image_value "$index" filename)"
  entry="$size@$scale"
  [[ "$(image_value "$index" idiom)" == "mac" ]] || die "$contents: image $index is not for the mac idiom"
  [[ "$wanted" == *" $entry "* ]] || die "$contents: image $index has a size macOS doesn't use: $entry"
  [[ "$found" != *" $entry "* ]] || die "$contents: $entry is listed twice"
  [[ "$filename" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*\.png$ ]] || die "$contents: $entry has an unsafe file name: $filename"
  [[ -f "$source_set/$filename" ]] || die "$entry: image not found: $source_set/$filename"

  points="${size%x*}"
  pixels=$((points * ${scale%x}))
  width="$(sips -g pixelWidth "$source_set/$filename" 2>/dev/null | awk '/pixelWidth/ { print $2 }')"
  height="$(sips -g pixelHeight "$source_set/$filename" 2>/dev/null | awk '/pixelHeight/ { print $2 }')"
  [[ "$width" == "$pixels" && "$height" == "$pixels" ]] ||
    die "$filename must be ${pixels}x${pixels} px for $entry, and is ${width:-?}x${height:-?}"
  # iconutil takes its images by name: icon_16x16.png, icon_16x16@2x.png and so on.
  suffix=""
  [[ "$scale" == "1x" ]] || suffix="@$scale"
  cp "$source_set/$filename" "$work/app.iconset/icon_$size$suffix.png"
  found="$found$entry "
  index=$((index + 1))
done
for entry in $wanted; do
  [[ "$found" == *" $entry "* ]] || die "$contents has no image for $entry"
done

actool="$(xcrun --find actool 2>/dev/null)" ||
  die "actool was not found. Install Xcode and select it with xcode-select."

# actool compiles an asset catalog, so the icon set goes into a temporary one.
catalog="$work/Assets.xcassets"
mkdir -p "$catalog" "$work/out"
printf '{ "info" : { "author" : "xcode", "version" : 1 } }\n' >"$catalog/Contents.json"
cp -R "$source_set" "$catalog/AppIcon.appiconset"

if ! "$actool" "$catalog" \
  --compile "$work/out" \
  --platform macosx \
  --minimum-deployment-target 15.6 \
  --app-icon AppIcon \
  --output-partial-info-plist "$work/partial.plist" \
  --errors --warnings --output-format human-readable-text >"$work/actool.log" 2>&1; then
  cat "$work/actool.log" >&2
  die "actool could not compile $source_set"
fi

[[ -f "$work/out/Assets.car" ]] || {
  cat "$work/actool.log" >&2
  die "actool did not write Assets.car"
}
iconutil --convert icns --output "$work/out/app.icns" "$work/app.iconset" 2>"$work/iconutil.log" || {
  cat "$work/iconutil.log" >&2
  die "iconutil could not write app.icns"
}

mkdir -p "$out_dir"
mv "$work/out/Assets.car" "$out_dir/Assets.car"
mv "$work/out/app.icns" "$out_dir/app.icns"
echo "compiled $out_dir/Assets.car and $out_dir/app.icns"
