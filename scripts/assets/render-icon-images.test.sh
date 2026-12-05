#!/bin/bash
# Tests for render-icon-images.sh. Run directly: ./scripts/assets/render-icon-images.test.sh
#
# Requires rsvg-convert: brew install librsvg

set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
render="$script_dir/render-icon-images.sh"
icons="$script_dir/../../resources/icon"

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

pixel_size() {
  local width height
  width="$(sips -g pixelWidth "$1" 2>/dev/null | awk '/pixelWidth/ { print $2 }')"
  height="$(sips -g pixelHeight "$1" 2>/dev/null | awk '/pixelHeight/ { print $2 }')"
  echo "${width}x${height}"
}

reject() {
  local description="$1" contents="$2"
  printf '%s\n' "$contents" >"$workdir/bad.txt"
  if "$render" "$workdir/bad.txt" "$icons" "$workdir/bad-out" >/dev/null 2>&1; then
    check "$description" fail
  else
    check "$description" pass
  fi
  [[ ! -e "$workdir/bad-out" ]] || { check "$description: wrote nothing" fail; rm -rf "$workdir/bad-out"; }
}

# --- the real lists ---------------------------------------------------------
# Renders a list and checks every image's size, then that each is committed at
# that size in <committed-dir>. Byte-for-byte equality with a fresh render would
# depend on the librsvg version.
check_list() {
  local name="$1" committed="$2" out="$workdir/$1.out" rendered=0 missing=0 actual source size destination
  if "$render" "$icons/$name" "$icons" "$out" >/dev/null 2>&1; then
    check "renders the real $name" pass
  else
    check "renders the real $name" fail
  fi

  while read -r source size destination; do
    [[ -z "${source-}" || "$source" == \#* || "$size" == "-" ]] && continue
    rendered=$((rendered + 1))
    actual="$(pixel_size "$out/$destination")"
    if [[ "$actual" == "$size" ]]; then
      check "$destination is $size" pass
    else
      check "$destination is $size (got ${actual:-nothing})" fail
    fi
    [[ "$(pixel_size "$committed/$destination")" == "$size" ]] || missing=$((missing + 1))
  done <"$icons/$name"
  if [[ "$rendered" -gt 0 ]]; then
    check "$name has PNG entries" pass
  else
    check "$name has PNG entries" fail
  fi
  if [[ "$missing" -eq 0 ]]; then
    check "every PNG in $name is committed at its size" pass
  else
    check "every PNG in $name is committed at its size ($missing missing or wrong)" fail
  fi
}

check_list product-logos.txt "$icons/logos"
if [[ -z "$(find "$workdir/product-logos.txt.out" -name '*.icon' -o -name '*.svg')" ]]; then
  check "copy-only entries are not rendered" pass
else
  check "copy-only entries are not rendered" fail
fi

# The app icon's images. The icon set's Contents.json names the same ten files.
check_list app-icon-images.txt "$icons/AppIcon.appiconset"
listed="$(grep -v '^[[:space:]]*#' "$icons/app-icon-images.txt" | awk 'NF == 3 { print $3 }' | LC_ALL=C sort)"
named="$(grep -o '"filename" *: *"[^"]*"' "$icons/AppIcon.appiconset/Contents.json" | sed 's/.*"\([^"]*\)"$/\1/' | LC_ALL=C sort)"
if [[ -n "$listed" && "$listed" == "$named" && "$(wc -l <<<"$listed")" -eq 10 ]]; then
  check "app-icon-images.txt lists the ten files Contents.json names" pass
else
  check "app-icon-images.txt lists the ten files Contents.json names" fail
fi
committed="$(cd "$icons/AppIcon.appiconset" && find . -name '*.png' | sed 's|^\./||' | LC_ALL=C sort)"
if [[ "$committed" == "$listed" ]]; then
  check "the icon set holds no other PNG" pass
else
  check "the icon set holds no other PNG" fail
fi

# --- bad input --------------------------------------------------------------
reject "rejects a missing source" "nope.svg 16x16 a/b.png"
reject "rejects a malformed size" "logo.svg 16 a/b.png"
reject "rejects a zero size" "logo.svg 0x16 a/b.png"
reject "rejects a missing field" "logo.svg 16x16"
reject "rejects an extra field" "logo.svg 16x16 a/b.png extra"
reject "rejects a parent-directory destination" "logo.svg 16x16 ../b.png"
reject "rejects an absolute destination" "logo.svg 16x16 /tmp/b.png"
reject "rejects shell characters" 'logo.svg 16x16 a/$(id).png'
reject "rejects rendering to a non-PNG" "logo.svg 16x16 a/b.svg"
reject "rejects a list with nothing to render" "logo.svg - a/b.svg"
reject "rejects a bad line after a good one" "logo.svg 16x16 a/b.png
logo.svg 16x16 ../c.png"

if "$render" "$workdir/missing.txt" "$icons" "$workdir/x" >/dev/null 2>&1; then
  check "rejects a missing list" fail
else
  check "rejects a missing list" pass
fi

if PATH="/usr/bin:/bin" "$render" "$icons/product-logos.txt" "$icons" "$workdir/x" 2>"$workdir/err" >/dev/null; then
  check "fails without rsvg-convert" fail
else
  grep -q "brew install librsvg" "$workdir/err" && check "fails without rsvg-convert, naming the fix" pass ||
    check "fails without rsvg-convert, naming the fix" fail
fi

echo
if [[ "$failures" -eq 0 ]]; then
  echo "All render-icon-images tests passed."
else
  echo "$failures render-icon-images test(s) failed."
fi
exit "$failures"
