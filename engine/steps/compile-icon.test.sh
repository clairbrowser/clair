#!/bin/bash
# Tests for compile-icon.sh. Run directly: ./engine/steps/compile-icon.test.sh
#
# Requires Xcode (actool and iconutil).

set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
compile="$script_dir/compile-icon.sh"
source_set="$script_dir/../../resources/icon/AppIcon.appiconset"

# The icon set's ten images: "<points> <scale> <file in the icon set> <iconutil's name>".
images=(
  "16 1 icon_16x16.png icon_16x16.png"
  "16 2 icon_16x16_2x.png icon_16x16@2x.png"
  "32 1 icon_32x32.png icon_32x32.png"
  "32 2 icon_32x32_2x.png icon_32x32@2x.png"
  "128 1 icon_128x128.png icon_128x128.png"
  "128 2 icon_128x128_2x.png icon_128x128@2x.png"
  "256 1 icon_256x256.png icon_256x256.png"
  "256 2 icon_256x256_2x.png icon_256x256@2x.png"
  "512 1 icon_512x512.png icon_512x512.png"
  "512 2 icon_512x512_2x.png icon_512x512@2x.png"
)

failures=0
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

check() {
  local description="$1" condition="$2"
  if [[ "$condition" == "pass" ]]; then
    echo "ok       $description"
  else
    echo "FAIL     $description"
    failures=$((failures + 1))
  fi
}

# Expects a failing run whose error output contains a phrase.
reject() {
  local description="$1" phrase="$2"
  shift 2
  if "$@" >/dev/null 2>"$workdir/err"; then
    check "$description" fail
  elif grep -qF -- "$phrase" "$workdir/err"; then
    check "$description" pass
  else
    check "$description (error did not name: $phrase)" fail
  fi
}

# Copies the real icon set to $workdir/<name>/AppIcon.appiconset and prints the copy's path.
copy_set() {
  mkdir -p "$workdir/$1"
  cp -R "$source_set" "$workdir/$1/AppIcon.appiconset"
  echo "$workdir/$1/AppIcon.appiconset"
}

# Writes a Contents.json for the given "<points> <scale> <file>" entries.
write_contents() {
  local file="$1" entry points scale name sep=""
  shift
  {
    printf '{ "images" : ['
    for entry in "$@"; do
      read -r points scale name <<<"$entry"
      printf '%s{ "idiom" : "mac", "size" : "%sx%s", "scale" : "%sx", "filename" : "%s" }' \
        "$sep" "$points" "$points" "$scale" "$name"
      sep=", "
    done
    printf '], "info" : { "author" : "xcode", "version" : 1 } }\n'
  } >"$file"
}

# --- the real source --------------------------------------------------------
out="$workdir/out"
if "$compile" "$source_set" "$out" >/dev/null 2>&1; then
  check "compiles resources/icon/AppIcon.appiconset" pass
else
  check "compiles resources/icon/AppIcon.appiconset" fail
fi

if [[ -f "$out/Assets.car" ]] && grep -q '"Name" : "AppIcon"' <<<"$(xcrun assetutil --info "$out/Assets.car" 2>/dev/null)"; then
  check "Assets.car holds an AppIcon" pass
else
  check "Assets.car holds an AppIcon" fail
fi

if [[ -f "$out/app.icns" ]] && iconutil -c iconset -o "$workdir/app.iconset" "$out/app.icns" 2>/dev/null; then
  check "app.icns converts back to an iconset" pass
else
  check "app.icns converts back to an iconset" fail
fi
missing=0
for image in "${images[@]}"; do
  read -r _ _ _ icns_name <<<"$image"
  [[ -f "$workdir/app.iconset/$icns_name" ]] || missing=$((missing + 1))
done
[[ "$missing" -eq 0 ]] && check "app.icns includes all ten images" pass ||
  check "app.icns includes all ten images ($missing missing)" fail

# Each size holds its own drawing, not a scaled copy of another: app.icns is what
# iconutil makes of the icon set's ten files, each under the size it is listed for.
mkdir -p "$workdir/expected.iconset"
for image in "${images[@]}"; do
  read -r _ _ set_name icns_name <<<"$image"
  cp "$source_set/$set_name" "$workdir/expected.iconset/$icns_name"
done
if iconutil -c icns -o "$workdir/expected.icns" "$workdir/expected.iconset" 2>/dev/null &&
    cmp -s "$workdir/expected.icns" "$out/app.icns"; then
  check "app.icns holds each size's own image" pass
else
  check "app.icns holds each size's own image" fail
fi
if cmp -s "$source_set/icon_16x16.png" "$source_set/icon_16x16_2x.png" ||
    cmp -s "$source_set/icon_32x32_2x.png" "$source_set/icon_128x128.png"; then
  check "the icon set's sizes are different images" fail
else
  check "the icon set's sizes are different images" pass
fi

if [[ ! -e "$out/AppIcon.icns" && ! -e "$out/partial.plist" && "$(find "$out" -type f | wc -l)" -eq 2 ]]; then
  check "writes only Assets.car and app.icns" pass
else
  check "writes only Assets.car and app.icns" fail
fi

# --- bad input --------------------------------------------------------------
reject "rejects missing arguments" "usage" "$compile"
reject "rejects a missing source" "not found" "$compile" "$workdir/AppIcon.appiconset" "$workdir/x"

mkdir -p "$workdir/named"
cp -R "$source_set" "$workdir/named/Other.appiconset"
reject "rejects a source not named AppIcon.appiconset" "must be named" "$compile" "$workdir/named/Other.appiconset" "$workdir/x"

mkdir -p "$workdir/empty/AppIcon.appiconset"
reject "rejects an icon set without Contents.json" "no Contents.json" "$compile" "$workdir/empty/AppIcon.appiconset" "$workdir/x"

set_dir="$(copy_set broken)"
printf '{ "images" : [ \n' >"$set_dir/Contents.json"
reject "rejects malformed Contents.json" "not valid JSON" "$compile" "$set_dir" "$workdir/x"

set_dir="$(copy_set short)"
entries=()
for image in "${images[@]:1}"; do
  read -r points scale set_name _ <<<"$image"
  entries+=("$points $scale $set_name")
done
write_contents "$set_dir/Contents.json" "${entries[@]}"
reject "rejects an icon set that lacks a size, naming it" "no image for 16x16@1x" "$compile" "$set_dir" "$workdir/x"

set_dir="$(copy_set twice)"
write_contents "$set_dir/Contents.json" "${entries[@]}" "32 1 icon_32x32.png"
reject "rejects a size listed twice" "listed twice" "$compile" "$set_dir" "$workdir/x"

set_dir="$(copy_set odd)"
write_contents "$set_dir/Contents.json" "64 1 icon_32x32_2x.png"
reject "rejects a size macOS doesn't use" "doesn't use" "$compile" "$set_dir" "$workdir/x"

set_dir="$(copy_set wrong-size)"
cp "$set_dir/icon_16x16_2x.png" "$set_dir/icon_16x16.png"
reject "rejects a PNG of the wrong size, naming it" "icon_16x16.png must be 16x16 px" "$compile" "$set_dir" "$workdir/x"

set_dir="$(copy_set gone)"
rm "$set_dir/icon_128x128.png"
reject "rejects a missing PNG" "image not found" "$compile" "$set_dir" "$workdir/x"

set_dir="$(copy_set unsafe)"
write_contents "$set_dir/Contents.json" "16 1 ../icon_16x16.png"
reject "rejects an unsafe file name" "unsafe file name" "$compile" "$set_dir" "$workdir/x"

reject "fails without actool, naming the fix" "Install Xcode" env DEVELOPER_DIR="$workdir/no-xcode" "$compile" "$source_set" "$workdir/x"

[[ ! -e "$workdir/x" ]] && check "failed runs write nothing" pass || check "failed runs write nothing" fail

echo
if [[ "$failures" -eq 0 ]]; then
  echo "All compile-icon tests passed."
else
  echo "$failures compile-icon test(s) failed."
fi
exit "$failures"
