# shellcheck shell=bash
# For tests: stands in for Apple's provisioning profiles. Source it, then put
# the folder fake_security fills first on PATH.

# What the fake certificate holds; any bytes do, since only its hash is compared.
fake_certificate="a signing certificate"
# shellcheck disable=SC2034 # The tests that source this use it.
fake_certificate_sha1="$(printf '%s' "$fake_certificate" | shasum -a 1 | cut -d ' ' -f 1 | tr '[:lower:]' '[:upper:]')"

# fake_profile <file> [<PlistBuddy command>]...: a good Developer ID profile, as
# the plist a real one decodes to, with the commands applied. FAKE_EXPIRY is when
# it expires, in place of 2044.
fake_profile() {
  local file="$1" entitlements=":Entitlements:com.apple"
  shift
  rm -f "$file"
  /usr/libexec/PlistBuddy \
    -c "Add $entitlements.application-identifier string TCQ6328PP6.com.clairbrowser.clair" \
    -c "Add $entitlements.developer.team-identifier string TCQ6328PP6" \
    -c "Add $entitlements.developer.aps-environment string production" \
    -c "Add $entitlements.developer.icloud-services string *" \
    -c "Add $entitlements.developer.icloud-container-environment array" \
    -c "Add $entitlements.developer.icloud-container-environment:0 string Production" \
    -c "Add $entitlements.developer.icloud-container-identifiers array" \
    -c "Add $entitlements.developer.icloud-container-identifiers:0 string iCloud.com.clairbrowser.clair" \
    "$file" >/dev/null
  plutil -insert ExpirationDate -date "${FAKE_EXPIRY-2044-01-01T00:00:00Z}" "$file"
  plutil -insert DeveloperCertificates -array "$file"
  plutil -insert DeveloperCertificates.0 -data "$(printf '%s' "$fake_certificate" | base64)" "$file"
  local command
  for command in "$@"; do
    /usr/libexec/PlistBuddy -c "$command" "$file" >/dev/null
  done
}

# fake_security <file> [<line>]...: a `security` that decodes a fake profile,
# and answers anything else with the lines.
fake_security() {
  local file="$1"
  shift
  {
    echo '#!/bin/bash'
    echo 'if [[ "$1" == cms ]]; then cp "$4" "$6"; exit; fi'
    printf '%s\n' "$@"
  } >"$file"
  chmod +x "$file"
}
