#!/bin/bash
# Tests for provisioning-profile.sh. Run directly:
# scripts/package/provisioning-profile.test.sh

set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$script_dir/provisioning-profile.sh"
# shellcheck source=scripts/package/fake-profile.sh
source "$script_dir/fake-profile.sh"

failures=0
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
# An account with no default keychain, like the release runner's, where some of
# `security`'s commands fail.
mkdir "$workdir/home"
export HOME="$workdir/home"
profile="$workdir/Clair.provisionprofile"

# expect <description> pass|fail <message> <certificate> [<PlistBuddy command>]...
expect() {
  local description="$1" expected="$2" message="$3" certificate="$4" status=0 output
  shift 4
  fake_profile "$profile" "$@"
  output="$("$script" check "$profile" "$certificate" 2>&1)" || status=$?
  if [[ ( "$expected" == pass && $status -eq 0 ) || ( "$expected" == fail && $status -ne 0 && "$output" == *"$message"* ) ]]; then
    echo "ok       $description"
  else
    echo "FAIL     $description"
    echo "$output" | sed 's/^/         /'
    failures=$((failures + 1))
  fi
}

that() {
  if [[ "$2" == "$3" ]]; then
    echo "ok       $1"
  else
    echo "FAIL     $1: '$2', expected '$3'"
    failures=$((failures + 1))
  fi
}

e=":Entitlements:com.apple"
expect "a good profile" pass "" "$fake_certificate_sha1"
expect "a hash in lower case" pass "" "$(tr '[:upper:]' '[:lower:]' <<<"$fake_certificate_sha1")"
expect "CloudKit by name" pass "" "$fake_certificate_sha1" \
  "Delete $e.developer.icloud-services" "Add $e.developer.icloud-services array" "Add $e.developer.icloud-services:0 string CloudKit"
expect "another app's" fail "for the App ID 'TCQ6328PP6.com.clairbrowser.com', not for com.clairbrowser.clair" "$fake_certificate_sha1" \
  "Set $e.application-identifier TCQ6328PP6.com.clairbrowser.com"
FAKE_EXPIRY=2020-01-01T00:00:00Z expect "an expired one" fail "expired on 2020-01-01" "$fake_certificate_sha1"
expect "another container" fail "doesn't allow the iCloud container" "$fake_certificate_sha1" \
  "Set $e.developer.icloud-container-identifiers:0 iCloud.com.clairbrowser.com"
expect "no CloudKit" fail "doesn't allow CloudKit" "$fake_certificate_sha1" "Delete $e.developer.icloud-services"
expect "no push notifications" fail "doesn't allow push notifications" "$fake_certificate_sha1" "Delete $e.developer.aps-environment"
expect "a renewed certificate it doesn't list" fail "a renewed certificate needs a new profile" "$(printf '%040d' 1)"
expect "no certificate to look for" fail "not a certificate's SHA-1" ""

echo "nonsense" >"$workdir/nonsense"
output="$("$script" check "$workdir/nonsense" "$fake_certificate_sha1" 2>&1)"
that "a file that isn't a profile" "$output" "provisioning-profile: nonsense isn't a provisioning profile"

base="$workdir/base.plist" out="$workdir/out.plist"
/usr/libexec/PlistBuddy -c "Add :com.apple.security.device.camera bool true" "$base" >/dev/null
written() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$out" 2>/dev/null
}
fake_profile "$profile"
"$script" entitlements "$profile" "$base" "$out"
that "keeps the entitlements there are" "$(written com.apple.security.device.camera)" true
that "claims CloudKit alone" "$(plutil -extract 'com\.apple\.developer\.icloud-services' json -o - "$out")" '["CloudKit"]'
that "a Developer ID profile is for Production" "$(written com.apple.developer.icloud-container-environment)" Production
that "with production's push notifications" "$(written com.apple.developer.aps-environment)" production
fake_profile "$profile" "Add $e.developer.icloud-container-environment:1 string Development" "Set $e.developer.aps-environment development"
"$script" entitlements "$profile" "$base" "$out"
that "a development profile is for Development" "$(written com.apple.developer.icloud-container-environment)" Development
that "with development's push notifications" "$(written com.apple.developer.aps-environment)" development

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
