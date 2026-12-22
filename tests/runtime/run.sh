#!/bin/bash
# Runs the runtime suite (change 1 design D12) against a packaged Clair.
#
#   run.sh prepare <engine.zip> <engine.json> <dir> [test selection]
#   run.sh test <dir> [xcodebuild options, such as -only-testing:AppTests]
#
# prepare packages the commit's Clair (ad hoc, trusting the test-only update key)
# and builds the tests. When the test selection, the -only-testing and
# -skip-testing options test will get, runs an update test (AppTests,
# UpdateMenuTests, IdleInstallTests), it also packages a newer Clair to update
# to, as a DMG, which needs dmgbuild, and makes the test appcasts.
# test starts the local web server and runs the tests, retrying a failed test
# once. The server also answers over HTTPS, with a certificate for
# www.google.com made for the run, whose key's hash goes to <dir>/tls/spki.txt:
# SearchTests starts Clair so that it trusts that key and reaches the server
# for that host, and gets its search suggestions there, not from Google. test
# writes the failing tests to <dir>/failures.txt, and the logs to
# <dir>/logs, with the crash reports macOS wrote for Clair meanwhile. It runs Clair with its layout check on (CLAIR_LAYOUT_CHECK), and
# fails the run when Clair logged a layout fault while the tests drove it:
# AppKit's report of constraints that can't all hold, or another of its layout
# errors, or the layout check's report of an ambiguous layout, and also when
# the log couldn't be read or doesn't show the check running. Those are in
# <dir>/logs/layout.log. It stops the run once two tests in a row exceed their
# time allowance: on a Mac whose display services stopped answering XCTest, every
# test after the first hangs at its start, and each would take its full two
# minutes. It also stops the run once xcodebuild has printed nothing for five
# minutes: after one such hang, the restarted test runner may never reach
# xcodebuild, which then waits without end.
#
# The tests delete Clair's data directory, its preferences and its keychain item
# for the current user, so this refuses to run anywhere but a hosted runner
# unless CLAIR_RUNTIME_DELETE_MY_DATA=1 says that losing them is fine.
# quality.yml sets it, since each of its jobs gets a fresh hosted runner.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
port=8123
# The server's HTTPS port, which SearchTests.swift names too.
tls_port=8124
base_url="http://localhost:$port"
project="$root/tests/runtime/ClairRuntimeTests.xcodeproj"
public_key="$root/tests/runtime/update-key/public-ed-key.txt"

die() {
  echo "runtime suite: $1" >&2
  exit 1
}

usage() {
  sed -n '/^#   run.sh prepare/,/^#   run.sh test/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

[[ "${RUNNER_ENVIRONMENT-}" == github-hosted || "${CLAIR_RUNTIME_DELETE_MY_DATA-}" == 1 ]] ||
  die "the tests delete Clair's data and keychain item for the current user. They run on a hosted runner, or locally with CLAIR_RUNTIME_DELETE_MY_DATA=1"

# The classes that update Clair from the test appcasts.
update_classes="AppTests UpdateMenuTests IdleInstallTests"

# Whether xcodebuild's test selection options run a test of an update class:
# with -only-testing, one names the target, a class or a test of one; without,
# everything runs but what -skip-testing names.
selects_update_tests() {
  local option only=0 class selected
  for option in "$@"; do
    [[ "$option" == -only-testing:* ]] && only=1
  done
  for class in $update_classes; do
    selected=$(( 1 - only ))
    for option in "$@"; do
      case "$option" in
        -only-testing:ClairRuntimeTests | "-only-testing:ClairRuntimeTests/$class" | "-only-testing:ClairRuntimeTests/$class/"*)
          selected=1 ;;
      esac
    done
    for option in "$@"; do
      case "$option" in
        -skip-testing:ClairRuntimeTests | "-skip-testing:ClairRuntimeTests/$class") selected=0 ;;
      esac
    done
    (( selected )) && return 0
  done
  return 1
}

prepare() {
  local engine="$1" engine_json="$2" dir="$3"
  shift 3
  local with_update=0
  if selects_update_tests "$@"; then
    with_update=1
  fi
  [[ -f "$engine" ]] || die "no engine at $engine"
  [[ -f "$engine_json" ]] || die "no engine.json at $engine_json"
  mkdir -p "$dir"
  dir="$(cd "$dir" && pwd -P)"

  local version build update_version update_build
  version="$(cat "$root/version.txt")"
  build="$(git -C "$root" rev-list --count HEAD)"
  update_version="$(awk -F . '{ printf "%d.%d.%d", $1, $2, $3 + 1 }' <<<"$version")"
  update_build=$((build + 1))

  local sparkle="$root/build/sparkle"
  "$root/scripts/package/fetch-sparkle.sh" "$sparkle" >/dev/null
  echo "==> Building ClairUI"
  xcodebuild -project "$root/native/ClairUI.xcodeproj" -scheme ClairUI \
    -configuration Release -destination "platform=macOS,arch=arm64" \
    -derivedDataPath "$dir/ClairUI-DerivedData" CODE_SIGNING_ALLOWED=NO -quiet build
  local clairui="$dir/ClairUI-DerivedData/Build/Products/Release/ClairUI.framework"

  package() {
    "$root/package.sh" --clairui "$clairui" --sparkle "$sparkle" --public-key "$public_key" "$@"
  }
  echo "==> Packaging $version ($build)"
  rm -rf "$dir/Clair.app" "$dir/www"
  package --version "$version" --build "$build" --no-dmg "$engine" "$dir/current"
  mv "$dir/current/Clair.app" "$dir/Clair.app"

  local www="$dir/www"
  mkdir -p "$www"
  cp -R "$root/tests/runtime/pages" "$www/pages"
  # The test extensions, which the suite loads with --load-extension.
  rm -rf "$dir/extensions"
  cp -R "$root/tests/runtime/extensions" "$dir/extensions"
  # The extension the install dialog offers, packed with a new key each time.
  python3 -I "$root/tests/runtime/make-crx.py" "$root/tests/runtime/extensions/install-prompt" \
    "$www/install-prompt.crx"

  if (( with_update )); then
    echo "==> Packaging the update, $update_version ($update_build), and the test appcasts"
    package --version "$update_version" --build "$update_build" "$engine" "$dir/update"
    local dmg="Clair-$update_version-arm64.dmg"
    mkdir -p "$www/update" "$www/up-to-date"
    cp "$dir/update/$dmg" "$www/update/$dmg"
    cp "$dir/update/$dmg" "$www/up-to-date/$dmg"
    "$root/scripts/make-test-appcast.sh" --sparkle "$sparkle" --appcast "$www/update/appcast.xml" \
      --dmg "$www/update/$dmg" --version "$update_version" --build "$update_build" \
      --base-url "$base_url/update"
    # The same build as the running one, which Sparkle doesn't offer.
    "$root/scripts/make-test-appcast.sh" --sparkle "$sparkle" --appcast "$www/up-to-date/appcast.xml" \
      --dmg "$www/up-to-date/$dmg" --version "$version" --build "$build" \
      --base-url "$base_url/up-to-date"
    rm -rf "$dir/update"
  else
    echo "==> No update test selected: skipping the update and its appcasts"
  fi

  jq -n --arg version "$version" --arg build "$build" \
    --arg updateVersion "$update_version" --arg updateBuild "$update_build" \
    --arg baseURL "$base_url" --slurpfile engine "$engine_json" \
    '{version: $version, build: $build, updateVersion: $updateVersion,
      updateBuild: $updateBuild, baseURL: $baseURL,
      chromiumVersion: $engine[0].chromium,
      ungoogledVersion: $engine[0].ungoogled_chromium}' >"$dir/config.json"
  cat "$dir/config.json"

  echo "==> Building the tests"
  xcodebuild -project "$project" -scheme ClairRuntimeTests \
    -destination "platform=macOS,arch=arm64" -derivedDataPath "$dir/DerivedData" \
    -quiet build-for-testing
}

# make_certificate <folder>: makes a key and a self-signed certificate for
# www.google.com there, for this run only, and writes the SHA-256 of the
# certificate's public key, in Base64, to spki.txt, as Chromium's
# --ignore-certificate-errors-spki-list takes it. Nothing trusts the
# certificate but a Clair started with that hash.
make_certificate() {
  local tls="$1"
  rm -rf "$tls"
  mkdir -p "$tls"
  openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=www.google.com" \
    -addext "subjectAltName=DNS:www.google.com" \
    -keyout "$tls/key.pem" -out "$tls/certificate.pem" 2>/dev/null ||
    die "couldn't make the test server's certificate"
  openssl x509 -in "$tls/certificate.pem" -pubkey -noout |
    openssl pkey -pubin -outform der |
    openssl dgst -sha256 -binary |
    base64 >"$tls/spki.txt"
  [[ "$(cat "$tls/spki.txt")" =~ ^[A-Za-z0-9+/]{43}=$ ]] ||
    die "couldn't hash the test server's public key"
}

run_tests() {
  local dir="$1"
  shift
  dir="$(cd "$dir" && pwd -P)"
  [[ -d "$dir/Clair.app" ]] || die "$dir has no Clair.app; run prepare first"
  if selects_update_tests "$@" && [[ ! -d "$dir/www/update" ]]; then
    die "these tests include update tests, but prepare packaged no update; run prepare with the same tests"
  fi
  mkdir -p "$dir/logs"
  : >"$dir/failures.txt"
  # An earlier run's results, which xcodebuild refuses to write over.
  rm -rf "$dir/results.xcresult"

  make_certificate "$dir/tls"
  python3 -I "$root/tests/runtime/server.py" "$dir/www" "$port" \
    "$tls_port" "$dir/tls/certificate.pem" "$dir/tls/key.pem" >"$dir/logs/server.log" 2>&1 &
  local server=$!
  # shellcheck disable=SC2064 # The PID is known now.
  trap "kill $server 2>/dev/null || true" EXIT

  # XCUITest can't drive the UI without this, and asks for a password otherwise.
  # A Mac that already lets it in without one needs no sudo, and may have no
  # terminal to ask for the password, as when an agent runs the suite.
  local automation_mode
  if ! automation_mode="$(automationmodetool 2>&1)" ||
      ! grep -q "DOES NOT REQUIRE user authentication" <<<"$automation_mode"; then
    sudo automationmodetool enable-automationmode-without-authentication
  fi

  local status=0 pid_file="$dir/xcodebuild.pid" started
  started="$(date '+%Y-%m-%d %H:%M:%S')"
  # xcodebuild passes on TEST_RUNNER_FOO to the tests as FOO, and the harness
  # passes CLAIR_LAYOUT_CHECK on to Clair. sh writes its PID, which xcodebuild
  # keeps through exec, for stop_on_hangs: a command started with & would
  # ignore the interrupt.
  # shellcheck disable=SC2016 # $0, $$ and $@ are sh's.
  TEST_RUNNER_CLAIR_RUNTIME_DIR="$dir" TEST_RUNNER_CLAIR_LAYOUT_CHECK=1 sh -c 'echo $$ >"$0"; exec "$@"' "$pid_file" \
    xcodebuild test-without-building \
    -project "$project" -scheme ClairRuntimeTests \
    -destination "platform=macOS,arch=arm64" -derivedDataPath "$dir/DerivedData" \
    -resultBundlePath "$dir/results.xcresult" \
    -retry-tests-on-failure -test-iterations 2 \
    -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 120 \
    "$@" 2>&1 | stop_on_hangs "$pid_file" || status=$?

  log show --last 2h --style compact --info \
    --predicate 'subsystem == "com.clairbrowser.clair" OR subsystem == "org.sparkle-project.Sparkle"' \
    >"$dir/logs/updates.log" 2>/dev/null || true
  # The crash reports macOS wrote for Clair and its helpers while the tests
  # ran: a crash otherwise leaves only XCTest's "crashed in main".
  find "$HOME/Library/Logs/DiagnosticReports" -maxdepth 1 -name 'Clair*' -newer "$pid_file" \
    -exec cp {} "$dir/logs/" \; 2>/dev/null || true

  if ! check_layout "$started" "$dir/logs/layout.log"; then
    echo "==> Clair logged layout faults while the tests ran, or they couldn't be read; see logs/layout.log:" >&2
    head -40 "$dir/logs/layout.log" >&2
    (( status != 0 )) || status=1
  fi

  if (( status != 0 )); then
    xcrun xcresulttool get test-results tests --path "$dir/results.xcresult" --format json 2>/dev/null |
      jq -r '.. | objects | select(.nodeType? == "Test Case" and .result? == "Failed") | .nodeIdentifier // .name' |
      sort -u >"$dir/failures.txt" || true
    echo "==> Failing tests:"
    cat "$dir/failures.txt"
  fi
  return "$status"
}

# check_layout <since> <file>: writes the layout faults Clair logged since the
# time <since> (as `log show --start` takes it) to <file>, and fails when there
# is any (adopt-idiomatic-appkit-window D12): AppKit's layout errors, such as
# "Unable to simultaneously satisfy constraints", and the reports of Clair's
# layout check (LayoutCheck.swift), which start with "Layout check:". An empty
# read proves nothing, so it also fails, saying why in <file>, when `log show`
# fails, or when the log has no "The layout check is on" from Clair: the check
# didn't run, or the log wasn't read.
check_layout() {
  local since="$1" file="$2" read
  read="$(mktemp)"
  if ! /usr/bin/log show --start "$since" --style compact --info --predicate \
    'process == "Clair" AND ((subsystem == "com.apple.AppKit" AND category == "Layout" AND (messageType == error OR messageType == fault)) OR (subsystem == "com.clairbrowser.clair" AND (eventMessage BEGINSWITH "Layout check:" OR eventMessage BEGINSWITH "The layout check is on")))' \
    >"$read" 2>&1; then
    { echo "runtime suite: couldn't read Clair's log since $since, so its layout faults are unknown:"; tail -5 "$read"; } >"$file"
    rm -f "$read"
    return 1
  fi
  grep -v -e '^Timestamp' -e 'The layout check is on' "$read" >"$file" || true
  if ! grep -q 'The layout check is on' "$read"; then
    echo "runtime suite: Clair's log since $since has no \"The layout check is on\": the check didn't run, or the log wasn't read, so its layout faults are unknown" >>"$file"
  fi
  rm -f "$read"
  [[ ! -s "$file" ]]
}

# The longest xcodebuild may print nothing, in seconds. A test logs its steps
# and ends within its two minutes, and collecting a hung test's spindump and
# restarting the runner took 130 seconds on a hosted runner.
silence_limit="${CLAIR_RUNTIME_SILENCE_LIMIT:-300}"
# Whole seconds without a leading zero, which arithmetic would read as octal.
[[ "$silence_limit" =~ ^[1-9][0-9]{0,5}$ ]] ||
  die "CLAIR_RUNTIME_SILENCE_LIMIT must be a number of seconds from 1 to 999999, not '$silence_limit'"

# interrupt <pid file>: interrupts the xcodebuild whose PID is in the file,
# which lets it write the result bundle, with its spindumps. It gets a TERM a
# minute later if it hasn't ended, and a KILL half a minute after that.
interrupt() {
  local pid
  pid="$(cat "$1")"
  kill -INT "$pid" 2>/dev/null || true
  (
    sleep 60
    kill -TERM "$pid" 2>/dev/null || exit 0
    sleep 30
    kill -KILL "$pid" 2>/dev/null || true
  ) >/dev/null 2>&1 &
}

# stop_on_silence <pid file> <stamp file>: interrupts xcodebuild once the stamp
# file, which stop_on_hangs touches for each line of output, is older than
# $silence_limit. It ends then, or when the stamp file is gone. bash 3.2's
# `read -t` can't do this: it reports a timeout as it does the end of the
# input, and drops the part of a line it had read.
stop_on_silence() {
  local pid_file="$1" stamp="$2" changed
  while sleep 5; do
    changed="$(stat -f %m "$stamp" 2>/dev/null)" || return 0
    if (( $(date +%s) - changed >= silence_limit )); then
      echo "runtime suite: xcodebuild printed nothing for $silence_limit seconds; stopping the run" >&2
      interrupt "$pid_file"
      return 0
    fi
  done
}

# stop_on_hangs <pid file>: passes xcodebuild's output through, and interrupts
# the xcodebuild whose PID is in the file once two tests in a row exceed their
# time allowance, or once it prints nothing for $silence_limit seconds. A test
# that hangs gets no passed or failed line, and XCTest goes on to the next
# test, so two in a row means the Mac, not one test.
stop_on_hangs() {
  local pid_file="$1" line hangs=0 stamp="$1.output" watcher
  : >"$stamp"
  stop_on_silence "$pid_file" "$stamp" &
  watcher=$!
  while IFS= read -r line; do
    printf '%s\n' "$line"
    : >"$stamp"
    case "$line" in
      *"exceeded execution time allowance"*)
        hangs=$((hangs + 1))
        if (( hangs == 2 )); then
          echo "runtime suite: two tests in a row exceeded their time allowance; stopping the run, as every test after them would too" >&2
          interrupt "$pid_file"
        fi ;;
      "Test Case '"*"' passed"* | "Test Case '"*"' failed"*) hangs=0 ;;
    esac
  done
  rm -f "$stamp"
  kill "$watcher" 2>/dev/null || true
}

case "${1-}" in
  prepare)
    shift
    (( $# >= 3 )) || usage
    prepare "$@"
    ;;
  test)
    shift
    (( $# >= 1 )) || usage
    run_tests "$@"
    ;;
  *) usage ;;
esac
