#!/bin/bash
# Checks the static properties a shipped Clair.app must have, and prints every
# failure before exiting non-zero.
#
#   verify-app.sh [options] path/to/Clair.app
#
# By default it runs every check, as a shipped package must pass them:
#
# - Identity (app-identity spec): the bundle name and identifier, helper
#   identifiers, no Chromium product name in the bundle names, the minimum macOS
#   version, and arm64-only Mach-O files.
# - Version and updates: the short version, an integer build number, the feed URL
#   and a public EdDSA key; and AppKit's observation tracking turned on.
# - Signing: strict signatures, Clair's team, the hardened runtime, Gatekeeper's
#   notarized verdict, a stapled ticket, Clair's own EdDSA key, no non-official
#   mark, and the iCloud and push entitlements with the profile that allows them.
#
# Options:
#   --version <x.y.z>  the version to expect (default: version.txt). A release
#                      package passes this, since it's built before the release
#                      commit updates version.txt.
#   --dmg <file>       also check the DMG's signature, Gatekeeper's verdict and
#                      its stapled ticket
#   --skip-signing     for a package signed ad hoc: skip the signing checks
#   --engine           for a bare engine: identity checks only

set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
bundle_id="com.clairbrowser.clair"
min_system_version="15.6"
feed_url="https://github.com/clairbrowser/clair/raw/main/.sparkle/appcast.xml"
team_id="TCQ6328PP6"
container="iCloud.com.clairbrowser.clair"

usage() {
  sed -n '/^#   verify-app.sh/,/^$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

app="" version="" dmg="" signing=true packaged=true
while (( $# > 0 )); do
  case "$1" in
    --version) version="${2-}"; shift 2 || usage ;;
    --dmg) dmg="${2-}"; shift 2 || usage ;;
    --skip-signing) signing=false; shift ;;
    --engine) signing=false; packaged=false; shift ;;
    -h|--help) usage ;;
    -*) echo "verify-app: unknown option: $1" >&2; exit 2 ;;
    *) [[ -z "$app" ]] || usage; app="$1"; shift ;;
  esac
done
failures=0

fail() {
  echo "FAIL     $1"
  failures=$((failures + 1))
}

pass() {
  echo "ok       $1"
}

plist_value() {
  /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null
}

[[ -n "$app" ]] || usage
if [[ -n "$dmg" ]] && ! $signing; then
  echo "verify-app: --dmg checks signing, so it can't go with --skip-signing or --engine" >&2
  exit 2
fi
[[ -z "$dmg" || -f "$dmg" ]] || { echo "verify-app: not a file: $dmg" >&2; exit 2; }
[[ -d "$app" ]] || { echo "verify-app: not a directory: $app" >&2; exit 2; }
app="${app%/}"
info="$app/Contents/Info.plist"
[[ -f "$info" ]] || { echo "verify-app: missing $info" >&2; exit 2; }

if [[ "$(basename "$app")" == "Clair.app" ]]; then
  pass "bundle is named Clair.app"
else
  fail "bundle is named $(basename "$app"), expected Clair.app"
fi

actual_id="$(plist_value "$info" CFBundleIdentifier)"
if [[ "$actual_id" == "$bundle_id" ]]; then
  pass "CFBundleIdentifier is $bundle_id"
else
  fail "CFBundleIdentifier is '$actual_id', expected $bundle_id"
fi

for key in CFBundleName CFBundleDisplayName; do
  value="$(plist_value "$info" "$key")"
  if [[ "$value" == *Chromium* || "$value" == *Chrome* ]]; then
    fail "$key is '$value', which names Chromium"
  else
    pass "$key ('${value}') does not name Chromium"
  fi
done

actual_min="$(plist_value "$info" LSMinimumSystemVersion)"
if [[ "$actual_min" == "$min_system_version" ]]; then
  pass "LSMinimumSystemVersion is $min_system_version"
else
  fail "LSMinimumSystemVersion is '$actual_min', expected $min_system_version"
fi

helpers=0
bad_helpers=0
while IFS= read -r -d '' helper; do
  helpers=$((helpers + 1))
  helper_id="$(plist_value "$helper/Contents/Info.plist" CFBundleIdentifier)"
  if [[ "$helper_id" != "$bundle_id."* ]]; then
    fail "helper $(basename "$helper") has identifier '$helper_id', expected a $bundle_id. prefix"
    bad_helpers=$((bad_helpers + 1))
  fi
done < <(find "$app/Contents" -path "$app/Contents/Frameworks/Sparkle.framework" -prune \
           -o -name '*.app' -type d -print0)
# Sparkle's Updater.app keeps Sparkle's own identifier: it is Sparkle's code,
# embedded unchanged and signed as itself.
if (( bad_helpers == 0 )); then
  pass "all $helpers helper apps use the $bundle_id. prefix"
fi

machos=0
bad_machos=0
# One run of file for them all, which prints a path, a NUL and what it is. A
# universal binary gets a line for each architecture too, with no such path.
while IFS= read -r -d '' file && IFS= read -r kind; do
  [[ "$kind" == *Mach-O* && -f "$file" ]] || continue
  machos=$((machos + 1))
  archs="$(lipo -archs "$file" 2>/dev/null)"
  if [[ "$archs" != "arm64" ]]; then
    fail "${file#"$app"/} has architectures '$archs', expected only arm64"
    bad_machos=$((bad_machos + 1))
  fi
done < <(find "$app" -type f -print0 | xargs -0 file -0 --)
if (( machos == 0 )); then
  fail "no Mach-O files found"
elif (( bad_machos == 0 )); then
  pass "all $machos Mach-O files are arm64 only"
fi

# --- other browsers' folders ------------------------------------------------------
# Clair keeps to its own data and configuration (engine/patches/clair/data-paths.patch), and
# no-first-run-page.patch keeps ungoogled-chromium's first run page, which names Chromium's
# folder, out of the build. A Chromium update could add these back. The one folder of
# Chrome's that Clair uses is for native messaging hosts (native-messaging-hosts.patch).
foreign_strings=(
  "Application Support/Chromium"
  "Chromium Initial Preferences"
  "Chromium Apps.localized"
  "Google Chrome Brand.plist"
  "Chrome Cloud Enrollment"
  ".org.chromium.Chromium.unexportable-keys"
)
frameworks=0
while IFS= read -r -d '' file; do
  frameworks=$((frameworks + 1))
  found=0
  # One pass of the 250 MB binary: a grep for each string takes 4 s.
  while IFS= read -r string; do
    if [[ "$string" != "Library/Google/Chrome/NativeMessagingHosts" ]]; then
      fail "Clair Framework names another browser's location: $string"
      found=$((found + 1))
    fi
  done < <(LC_ALL=C perl -0777 -ne '
    BEGIN { $names = join "|", map { quotemeta } splice(@ARGV, 1) }
    print "$1\n" while m{($names|Library/Google/Chrome[\x20-\x7e]*)}g' "$file" "${foreign_strings[@]}" | sort -u)
  if (( found == 0 )); then
    pass "Clair Framework names no other browser's locations"
  fi
done < <(find "$app/Contents/Frameworks" -type f -name 'Clair Framework' -print0 2>/dev/null)
if (( frameworks == 0 )); then
  fail "no Clair Framework binary found"
fi

# --- version and updates --------------------------------------------------------
if $packaged; then
  if [[ -z "$version" ]]; then
    version="$(cat "$root/version.txt" 2>/dev/null)"
  fi
  actual_version="$(plist_value "$info" CFBundleShortVersionString)"
  if [[ -n "$version" && "$actual_version" == "$version" ]]; then
    pass "CFBundleShortVersionString is $version"
  else
    fail "CFBundleShortVersionString is '$actual_version', expected '$version'"
  fi

  actual_build="$(plist_value "$info" CFBundleVersion)"
  if [[ "$actual_build" =~ ^[1-9][0-9]*$ ]]; then
    pass "CFBundleVersion ($actual_build) is an integer"
  else
    fail "CFBundleVersion is '$actual_build', expected an integer"
  fi

  actual_feed="$(plist_value "$info" SUFeedURL)"
  if [[ "$actual_feed" == "$feed_url" ]]; then
    pass "SUFeedURL is Clair's feed"
  else
    fail "SUFeedURL is '$actual_feed', expected $feed_url"
  fi

  actual_key="$(plist_value "$info" SUPublicEDKey)"
  if [[ "$actual_key" =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
    pass "SUPublicEDKey is present"
  else
    fail "SUPublicEDKey is '$actual_key', expected a base64 Ed25519 public key"
  fi

  # macOS 15 follows observable values in AppKit's layout and drawing only with
  # this key.
  actual_tracking="$(plist_value "$info" NSObservationTrackingEnabled)"
  if [[ "$actual_tracking" == true ]]; then
    pass "NSObservationTrackingEnabled is true"
  else
    fail "NSObservationTrackingEnabled is '$actual_tracking', expected true"
  fi
fi

# --- signing ------------------------------------------------------------------------
# Passes when Gatekeeper's verdict on $1, assessed with the remaining arguments,
# says Apple notarized it for Clair's team.
check_gatekeeper() {
  local target="$1" name assessment
  shift
  name="$(basename "$target")"
  if assessment="$(spctl --assess -vv "$@" "$target" 2>&1)" \
      && [[ "$assessment" == *"source=Notarized Developer ID"* && "$assessment" == *"($team_id)"* ]]; then
    pass "Gatekeeper accepts $name as notarized for team $team_id"
  else
    fail "Gatekeeper's verdict on $name: $assessment"
  fi
}

check_stapled() {
  local name
  name="$(basename "$1")"
  if xcrun stapler validate "$1" >/dev/null 2>&1; then
    pass "$name has a valid stapled ticket"
  else
    fail "$name has no valid stapled ticket"
  fi
}

if $signing; then
  if verification="$(codesign --verify --deep --strict "$app" 2>&1)"; then
    pass "the app and every nested bundle pass codesign --verify --strict"
  else
    fail "codesign --verify --strict: $verification"
  fi

  signature="$(codesign -dv "$app" 2>&1)"
  if [[ "$signature" == *"TeamIdentifier=$team_id"* ]]; then
    pass "signed by team $team_id"
  else
    fail "not signed by team $team_id"
  fi
  if grep -Eq '^CodeDirectory .*flags=[^ ]*\(.*runtime.*\)' <<<"$signature"; then
    pass "signed with the hardened runtime"
  else
    fail "not signed with the hardened runtime"
  fi

  check_gatekeeper "$app" --type execute
  check_stapled "$app"

  # The test-only key must never reach a shipped package.
  committed_key="$(tr -d '[:space:]' <"$root/.sparkle/public-ed-key.txt" 2>/dev/null)"
  if [[ -n "$committed_key" && "$actual_key" == "$committed_key" ]]; then
    pass "SUPublicEDKey is Clair's own key"
  else
    fail "SUPublicEDKey isn't the key in .sparkle/public-ed-key.txt"
  fi
  if [[ -z "$(plist_value "$info" ClairNonOfficialPackage)" ]]; then
    pass "not marked as a non-official package"
  else
    fail "marked ClairNonOfficialPackage, which turns on ClairUI's test overrides"
  fi

  # Without the profile, macOS wouldn't launch an app with these entitlements;
  # without the entitlements, Clair couldn't sync.
  claimed="$(codesign -d --entitlements - --xml "$app" 2>/dev/null)"
  entitlement() {
    plutil -extract "${1//./\\.}" "$2" -o - - <<<"$claimed" 2>/dev/null
  }
  if [[ "$(entitlement com.apple.application-identifier raw)" == "$team_id.$bundle_id" \
      && "$(entitlement com.apple.developer.icloud-container-identifiers json)" == "[\"$container\"]" \
      && "$(entitlement com.apple.developer.icloud-services json)" == '["CloudKit"]' \
      && "$(entitlement com.apple.developer.icloud-container-environment raw)" == Production \
      && "$(entitlement com.apple.developer.aps-environment raw)" == production ]]; then
    pass "signed for iCloud and push notifications, in Production"
  else
    fail "not signed for $container and push notifications in Production"
  fi
  # Its extraction writes codesign0, the signing certificate, beside the prefix.
  certificates="$(mktemp -d "${TMPDIR:-/tmp}/clair-verify.XXXXXX")"
  codesign -d --extract-certificates="$certificates/codesign" "$app" 2>/dev/null
  certificate="$(shasum -a 1 "$certificates/codesign0" 2>/dev/null | cut -d ' ' -f 1)"
  rm -rf "$certificates"
  if problem="$("$root/scripts/package/provisioning-profile.sh" check "$app/Contents/embedded.provisionprofile" "$certificate" 2>&1)"; then
    pass "the embedded provisioning profile allows it, and lists the signing certificate"
  else
    fail "the embedded provisioning profile: ${problem#provisioning-profile: }"
  fi

  if [[ -n "$dmg" ]]; then
    if verification="$(codesign --verify --strict "$dmg" 2>&1)"; then
      pass "$(basename "$dmg") passes codesign --verify --strict"
    else
      fail "codesign --verify --strict: $verification"
    fi
    check_gatekeeper "$dmg" --type open --context context:primary-signature
    check_stapled "$dmg"
  fi
fi

echo
if (( failures > 0 )); then
  echo "$failures check(s) failed"
  exit 1
fi
echo "all checks passed"
