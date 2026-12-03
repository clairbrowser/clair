#!/bin/bash
# Tests for download-engine.sh, with a fake gh that serves a release's assets
# as FAKE_GH says (good, a corrupt zip, no checksum file, or a failed download)
# and records its arguments.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/download-engine.sh"
work="$(mktemp -d)"
work="$(cd "$work" && pwd -P)"
trap 'rm -rf "$work"' EXIT
failures=0

key=0123456789abcdef
zip="Clair-Chromium-Engine-$key-arm64.zip"

mkdir "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_GH_LOG"
[[ "$1 $2" == "release download" && "$4 $6" == "--repo --dir" && $# == 7 ]] || exit 9
tag="$3" dir="$7" key="${3#chromium-engine-}"
zip="Clair-Chromium-Engine-$key-arm64.zip"
case "$FAKE_GH" in
  fail) echo "release not found" >&2; exit 1 ;;
esac
[[ -d "$dir" ]] || { echo "no folder $dir" >&2; exit 1; }
echo "engine $tag" >"$dir/$zip"
echo '{"key": "'"$key"'"}' >"$dir/engine.json"
case "$FAKE_GH" in
  good) (cd "$dir" && shasum -a 256 "$zip" >"$zip.sha256") ;;
  corrupt) (cd "$dir" && shasum -a 256 "$zip" >"$zip.sha256"); echo "changed" >>"$dir/$zip" ;;
  nosum) ;;
esac
FAKE
chmod +x "$work/bin/gh"

# run <gh mode> <argument>...: runs the script in $work, keeping its exit
# status in $status and its output in out and err.
run() {
  : >"$work/log"
  status=0
  (cd "$work" && PATH="$work/bin:$PATH" FAKE_GH_LOG="$work/log" FAKE_GH="$1" \
    "$script" "${@:2}" >"$work/out" 2>"$work/err") || status=$?
}

check() {
  local name="$1" expected="$2"
  if [[ "$status" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $status, expected $expected"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

check_out() {
  local name="$1" expected="$2"
  if [[ "$(cat "$work/out")" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: printed '$(cat "$work/out")', expected '$expected'"
    cat "$work/err"
    failures=$((failures + 1))
  fi
}

check_err() {
  local name="$1" pattern="$2"
  if grep -qF -- "$pattern" "$work/err"; then
    echo "ok       $name"
  else
    echo "FAIL     $name: no '$pattern' in:"
    cat "$work/err"
    failures=$((failures + 1))
  fi
}

check_log() {
  local name="$1" expected="$2"
  if [[ "$(cat "$work/log")" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: gh was called with '$(cat "$work/log")', expected '$expected'"
    failures=$((failures + 1))
  fi
}

# A new folder, as quality.yml and release.yml give it.
run good --repo clairbrowser/engine "$key" "$work/engine"
check "a good engine downloads" 0
check_out "it prints the zip's path" "$work/engine/$zip"
check_log "it downloads every asset of the key's release into the folder" \
  "release download chromium-engine-$key --repo clairbrowser/engine --dir $work/engine"
check_err "it says what it downloads" "Downloading chromium-engine-$key from clairbrowser/engine"
check_err "it shows the checksum passing" "$zip: OK"
if [[ -f "$work/engine/$zip" && -f "$work/engine/$zip.sha256" && -f "$work/engine/engine.json" ]]; then
  echo "ok       the zip, its checksum and engine.json are in the folder"
else
  echo "FAIL     the folder lacks an asset: $(ls "$work/engine")"
  failures=$((failures + 1))
fi

# A folder that exists, named relative to the working directory.
mkdir -p "$work/existing"
run good "$key" relative/engine --repo someone/engines
check "the folder may be relative, and --repo come last" 0
check_out "it prints the relative path" "relative/engine/$zip"
check_log "the repository is passed on" \
  "release download chromium-engine-$key --repo someone/engines --dir relative/engine"
run good --repo clairbrowser/engine "$key" "$work/existing"
check "an existing folder is used" 0

run corrupt --repo clairbrowser/engine "$key" "$work/corrupt"
check "a zip that doesn't match its checksum fails" 1
check_out "a failed check prints no path" ""
check_err "it names the zip that failed" "$zip failed its SHA-256 check"

run nosum --repo clairbrowser/engine "$key" "$work/nosum"
check "a release without the checksum file fails" 1
check_out "a missing checksum prints no path" ""

run fail --repo clairbrowser/engine "$key" "$work/fail"
check "a failed download fails" 1
check_out "a failed download prints no path" ""
check_err "it says the download failed" "couldn't download chromium-engine-$key from clairbrowser/engine"

# Bad input is refused, without asking gh.
for args in "--repo clairbrowser/engine $key" \
  "$key x" \
  "--repo clairbrowser/engine $key x extra" \
  "--repo clairbrowser/engine 0123456789ABCDEF x" \
  "--repo clairbrowser/engine abc x" \
  "--repo clairbrowser $key x" \
  "--repo clairbrowser/engine $key --dir" \
  "--repo"; do
  read -r -a argv <<<"$args"
  run good "${argv[@]}"
  check "refuses: $args" 2
  check_log "asks gh nothing for: $args" ""
done
run good --repo clairbrowser/engine "$key" ""
check "refuses an empty folder name" 2
run good --repo "clairbrowser/engine --clobber" "$key" x
check "refuses a repository with options in it" 2
if [[ ! -e "$work/x" ]]; then
  echo "ok       bad input creates no folder"
else
  echo "FAIL     bad input created $work/x"
  failures=$((failures + 1))
fi

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
