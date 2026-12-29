#!/bin/bash
# Packages the checkout's ClairUI and launches a test copy of Clair for the
# probe (tests/probe/README.md), with a fresh throwaway profile and the mock
# keychain, so the owner's Clair data and keychain item stay untouched.
#
#   launch-clair.sh [--port <n>] [--flag <switch>]... [--env <NAME=value>]...
#                   [--language <id>[,<id>]...] [--double-strings] [--keep-profile]
#                   [--list-server <url> | --list-updates]
#                   [--first-run] [--app <path>] [url]...
#
# --first-run launches it as Chromium's first run of its profile (--force-first-run in place of --no-first-run), so
# onboarding shows (docs/native-window.md, "Onboarding"). --keep-profile alone relaunches it until Get Started;
# with --first-run as well, the launch is a first run again, which marks onboarding unfinished.
#
# --app launches a Clair already packaged under build/probe/ instead of packaging the checkout's. --keep-profile relaunches on the profile the last launch used, as a quit
# and relaunch would, instead of a fresh one; the packaged app is reused when
# the checkout's engine key hasn't changed. --port opens the DevTools protocol on that port. --flag passes a switch to
# Chromium, such as --flag --extension-mime-request-handling=always-prompt-for-install. --env sets an environment
# variable in Clair, such as --env CLAIR_TEST_FEED_URL=http://localhost:8000/appcast.xml for a local appcast
# (docs/updates.md). --language runs it in those languages, in order of preference, such as fr, fr-CA or it,fr,
# with the first one's region; without it, Clair runs in English with the United States region, whatever the
# Mac's language. --double-strings shows every string Clair looks up in its
# catalog twice, so text that isn't looked up stands out (docs/native-window.md,
# "Localization"). Launching again quits the previous test copy first; the probe
# stops with it, so start it again. The test copy runs with its layout check on
# (CLAIR_LAYOUT_CHECK), which logs an error for each ambiguous layout it finds;
# resize-walk.sh reads those. Unless --env gives CLAIR_TEST_FEED_URL, Sparkle checks a feed that doesn't answer:
# from the real one, it would download a newer release and install it over the test copy as the copy quits.
#
# It downloads no filter list, unless --list-server gives a server to stand for their publishers, or --list-updates lets
# it ask the publishers themselves (docs/content-blocking.md, "Testing").
#
# Like scripts/run-local.sh, it needs the published engine for the
# checkout's engine key.
#
# For tests only: CLAIR_PROBE_PRINT_ARGUMENTS=1 prints the arguments Clair would
# get, one per line, and exits before packaging or launching anything.

set -euo pipefail
# shellcheck source=tests/probe/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# It changes Clair's preferences: one script at a time (lib.sh). Run by
# compare.sh or resize-walk.sh, it's under their lock already.
hold_preferences "$@"

port="" app="" urls=() flags=() envs=(--env CLAIR_LAYOUT_CHECK=1) keep="" first_run="" lists=--clair-content-blocking-no-list-updates languages="en" locale="en_US" double=NO
while (($# > 0)); do
  case "$1" in
    --port) port="${2-}"; shift 2 || die "--port needs a number" ;;
    --flag)
      [[ "${2-}" == --* ]] || die "--flag needs a switch starting with --"
      flags+=("$2"); shift 2 ;;
    --env)
      [[ "${2-}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || die "--env needs NAME=value"
      envs+=(--env "$2"); shift 2 ;;
    --language)
      [[ "${2-}" =~ ^[a-z]{2,3}(-[A-Za-z0-9]+)*(,[a-z]{2,3}(-[A-Za-z0-9]+)*)*$ ]] \
        || die "--language needs language identifiers such as fr, fr-CA or it,fr"
      languages="$2" locale="${2%%,*}"; locale="${locale//-/_}"; shift 2 ;;
    --double-strings) double=YES; shift ;;
    --keep-profile) keep=1; shift ;;
    --first-run) first_run=1; shift ;;
    --list-server)
      [[ "${2-}" == http*://* ]] || die "--list-server needs a URL"
      lists="--clair-content-blocking-list-server=$2"; shift 2 ;;
    --list-updates) lists=""; shift ;;
    --app)
      [[ -x "${2-}/Contents/MacOS/Clair" ]] || die "--app needs a packaged Clair.app"
      app="$(cd "$2" && pwd -P)"
      # A test copy is quit by its path, so it's never one the owner runs.
      [[ "$app" == "$(cd "$work" && pwd -P)"/* ]] || die "--app takes a Clair packaged under $work"
      shift 2 ;;
    -h | --help) sed -n '/^#   launch-clair.sh/,/^#  *\[--first-run/p' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2 ;;
    *) urls+=("$1"); shift ;;
  esac
done
[[ -z "$port" || "$port" =~ ^[0-9]+$ ]] || die "--port needs a number"
[[ " ${envs[*]} " == *" CLAIR_TEST_FEED_URL="* ]] || envs+=(--env CLAIR_TEST_FEED_URL=http://127.0.0.1:9/appcast.xml)

profile="$work/profile"
args=(--user-data-dir="$profile" --use-mock-keychain)
if [[ -n "$first_run" ]]; then args+=(--force-first-run); else args+=(--no-first-run); fi
args+=(--no-default-browser-check)
[[ -n "$port" ]] && args+=(--remote-debugging-port="$port")
[[ -n "$lists" ]] && args+=("$lists")
((${#flags[@]} > 0)) && args+=("${flags[@]}")
((${#urls[@]} > 0)) && args+=("${urls[@]}")
if [[ "${CLAIR_PROBE_PRINT_ARGUMENTS-}" == 1 ]]; then
  printf '%s\n' "${args[@]}"
  exit 0
fi

mkdir -p "$work"
build_tools
if [[ -z "$app" ]]; then
  echo "Packaging ClairUI…"
  "$root/scripts/run-local.sh" --no-launch --work "$work/clair" >"$work/package.log" 2>&1 \
    || { tail -5 "$work/package.log" >&2; die "packaging failed; see $work/package.log"; }
  app="$(tail -1 "$work/package.log")"
  [[ -d "$app" ]] || die "packaging printed no app; see $work/package.log"
fi

# Quit the previous test copy, and only it.
quit_test_clair
# pkill leaves Chromium's code-sign clone behind, several hundred MB each.
"$root/scripts/clean-code-sign-clones.sh" "$clair_id" || true
echo "$app" >"$work/clair-app"
"$lsregister" -f "$app"
unregister_other_clairs "$app"

[[ -n "$keep" ]] || rm -rf "$profile"

# The language, the region and doubled strings are Clair's preferences for
# this launch, not arguments, which Chromium would open as tabs. The test copy
# shares the owner's Clair's preferences, so the earlier values go back once it
# has started, and only this launch reads these.
saved="$work/language-defaults.plist"
defaults export "$clair_id" "$saved" 2>/dev/null || plutil -create xml1 "$saved"
restore_language() {
  local key value
  for key in AppleLanguages AppleLocale NSDoubleLocalizedStrings; do
    if value="$(plutil -extract "$key" xml1 -o - "$saved" 2>/dev/null)"; then
      defaults write "$clair_id" "$key" "$value"
    else
      defaults delete "$clair_id" "$key" 2>/dev/null || true
    fi
  done
  rm -f "$saved"
}
trap restore_language EXIT
IFS=, read -r -a language_list <<<"$languages"
defaults write "$clair_id" AppleLanguages -array "${language_list[@]}"
defaults write "$clair_id" AppleLocale -string "$locale"
if [[ "$double" == YES ]]; then
  defaults write "$clair_id" NSDoubleLocalizedStrings -bool YES
else
  defaults delete "$clair_id" NSDoubleLocalizedStrings 2>/dev/null || true
fi
open -n "${envs[@]}" "$app" --args "${args[@]}"

# Its windows, not those of another Clair the owner may be running.
for _ in $(seq 1 40); do
  pid="$(pgrep -f "^$app/Contents/MacOS/Clair( |$)" | head -1 || true)"
  if [[ -n "$pid" ]] && grep -q "on screen" <<<"$("$bin/windows" "$pid")"; then
    "$bin/windows" "$pid" | grep "on screen"
    exit 0
  fi
  sleep 0.5
done
die "Clair showed no window in 20 s"
