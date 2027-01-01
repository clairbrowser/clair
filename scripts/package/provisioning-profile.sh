#!/bin/bash
# Checks the provisioning profile that lets Clair use iCloud and push
# notifications, and writes the entitlements it allows. macOS doesn't launch an
# app that claims them without a profile that allows them and lists the
# certificate it's signed with.
#
#   provisioning-profile.sh check <profile> <certificate-sha1>
#   provisioning-profile.sh entitlements <profile> <base.plist> <out.plist>
#
# check prints the first thing that's wrong and fails. The SHA-1 is the one
# `security find-identity` prints before a signing identity. entitlements writes
# <base.plist> with Clair's iCloud and push entitlements added: for Production
# with a Developer ID profile, and for Development with a development one.

set -euo pipefail

bundle_id="com.clairbrowser.clair"
container="iCloud.com.clairbrowser.clair"

die() {
  echo "provisioning-profile: $1" >&2
  exit 1
}

usage() {
  sed -n '/^#   provisioning-profile.sh/,/^$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

action="${1-}" profile="${2-}"
[[ ( "$action" == check && $# -eq 3 ) || ( "$action" == entitlements && $# -eq 4 ) ]] || usage
[[ -s "$profile" ]] || die "no provisioning profile at $profile"

work="$(mktemp -d "${TMPDIR:-/tmp}/clair-profile.XXXXXX")"
trap 'rm -rf "$work"' EXIT
plist="$work/profile.plist"
# Not `security cms -D`, which fails in an account with no default keychain, like
# the release runner's. Nothing here checks who signed the profile: macOS does.
/usr/bin/openssl smime -verify -noverify -inform der -in "$profile" -out "$plist" 2>/dev/null &&
  plutil -extract Entitlements xml1 -o /dev/null "$plist" >/dev/null 2>&1 ||
  die "$(basename "$profile") isn't a provisioning profile"

# A value of the profile, or nothing when it has none.
value() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2>/dev/null || true
}

# Whether the entitlement $1, a string or a list, allows $2.
allows() {
  grep -qxF -e "$2" <<<"$(value "Entitlements:$1" | sed 's/^[[:space:]]*//')"
}

app_id="$(value Entitlements:com.apple.application-identifier)"
team="$(value Entitlements:com.apple.developer.team-identifier)"

if [[ "$action" == check ]]; then
  certificate="$(tr '[:lower:]' '[:upper:]' <<<"$3")"
  [[ "$certificate" =~ ^[0-9A-F]{40}$ ]] || die "not a certificate's SHA-1: $3"
  [[ -n "$team" && "$app_id" == "$team.$bundle_id" ]] ||
    die "the provisioning profile is for the App ID '$app_id', not for $bundle_id. Make one for $bundle_id."
  expiry="$(plutil -extract ExpirationDate raw -o - "$plist" 2>/dev/null || true)"
  expiry_epoch="$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$expiry" +%s 2>/dev/null || echo 0)"
  (( expiry_epoch > $(date +%s) )) || die "the provisioning profile expired on ${expiry:-an unknown date}. Make a new one."
  allows com.apple.developer.icloud-container-identifiers "$container" ||
    die "the provisioning profile doesn't allow the iCloud container $container. Assign it to the App ID, then make the profile again."
  allows com.apple.developer.icloud-services CloudKit || allows com.apple.developer.icloud-services '*' ||
    die "the provisioning profile doesn't allow CloudKit. Turn on iCloud with CloudKit for the App ID, then make the profile again."
  [[ -n "$(value Entitlements:com.apple.developer.aps-environment)" ]] ||
    die "the provisioning profile doesn't allow push notifications. Turn them on for the App ID, then make the profile again."
  listed=false
  count="$(plutil -extract DeveloperCertificates raw -o - "$plist" 2>/dev/null || echo 0)"
  for (( i = 0; i < count; i++ )); do
    sha1="$(plutil -extract "DeveloperCertificates.$i" raw -o - "$plist" | base64 -D | shasum -a 1 | cut -d ' ' -f 1 | tr '[:lower:]' '[:upper:]')"
    [[ "$sha1" != "$certificate" ]] || listed=true
  done
  $listed ||
    die "the provisioning profile doesn't list the signing certificate. Make one that does: a renewed certificate needs a new profile."
  exit 0
fi

base="$3" out="$4"
[[ -f "$base" ]] || die "no entitlements at $base"
# A Developer ID profile allows Production alone, and a development one both.
environment=Production
allows com.apple.developer.icloud-container-environment Development && environment=Development
cp "$base" "$out"
/usr/libexec/PlistBuddy \
  -c "Add :com.apple.application-identifier string $app_id" \
  -c "Add :com.apple.developer.team-identifier string $team" \
  -c "Add :com.apple.developer.icloud-services array" \
  -c "Add :com.apple.developer.icloud-services:0 string CloudKit" \
  -c "Add :com.apple.developer.icloud-container-identifiers array" \
  -c "Add :com.apple.developer.icloud-container-identifiers:0 string $container" \
  -c "Add :com.apple.developer.icloud-container-environment string $environment" \
  -c "Add :com.apple.developer.aps-environment string $(value Entitlements:com.apple.developer.aps-environment)" \
  "$out" >/dev/null || die "couldn't write $out"
