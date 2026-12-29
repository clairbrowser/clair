#!/bin/bash
# Tests for crate-status.sh, with a fake curl that answers for crates.io's index
# and OSV.dev.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/crate-status.sh"
work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
failures=0

mkdir "$work/bin" "$work/index"
cat >"$work/bin/curl" <<'FAKE'
#!/bin/bash
url="${!#}"
printf '%s\n' "$*" >>"$FAKE/curl.log"
case "$url" in
  https://index.crates.io/*) cat "$FAKE/index/${url##*/}" ;;
  https://api.osv.dev/v1/querybatch) [[ -s "$FAKE/osv" ]] && cat "$FAKE/osv" ;;
  *) exit 6 ;;
esac
FAKE
chmod +x "$work/bin/curl"
printf '# A comment.\n[adblock]\nversion = 0.14.0\nurl = https://x.test/adblock-%%(version)s.crate\n\n[phf]\nversion = 0.11.3\n' \
  >"$work/crates.ini"

# index <crate> <version>[:yanked]...
index() {
  local name="$1" version yanked
  shift
  : >"$work/index/$name"
  for version in "$@"; do
    yanked=false
    [[ "$version" != *:yanked ]] || yanked=true
    printf '{"name":"%s","vers":"%s","yanked":%s}\n' "$name" "${version%:yanked}" "$yanked" >>"$work/index/$name"
  done
}

# A state with nothing to say.
quiet() {
  index adblock 0.13.11 0.14.0
  index phf 0.11.3 0.12.0
  echo '{"results":[{},{}]}' >"$work/osv"
}

run() {
  : >"$work/curl.log"
  PATH="$work/bin:$PATH" FAKE="$work" "$script" "${1:-$work/crates.ini}" >"$work/out" 2>"$work/err"
  status=$?
}

fail() {
  echo "FAIL     $1"
  cat "$work/out" "$work/err"
  failures=$((failures + 1))
}
# prints <name> <line>: it exits 0 and prints exactly that.
prints() { if [[ "$status" == 0 && "$(cat "$work/out")" == "$2" ]]; then echo "ok       $1"; else fail "$1"; fi; }
refuses() { if [[ "$status" == 1 && ! -s "$work/out" && -s "$work/err" ]]; then echo "ok       $1"; else fail "$1"; fi; }
asked() { if grep -qF -- "$2" "$work/curl.log"; then echo "ok       $1"; else fail "$1"; fi; }

# shellcheck disable=SC2016 # Markdown's backquotes
newest='`adblock` 0.14.0 is the newest.'
none=" None of the 2 pinned crates has an advisory or was withdrawn."

quiet
run
prints "current crates" "$newest$none"
asked "a crate is looked up by the index's path" "https://index.crates.io/ad/bl/adblock"
asked "one with a short name too" "https://index.crates.io/3/p/phf"
asked "advisories are asked for by version" '"version": "0.11.3"'

# By number, not by place or as text. phf's newer version isn't news.
index adblock 0.13.11 0.15.2 0.14.0 0.15.10 0.9.0
run
# shellcheck disable=SC2016
prints "a newer adblock" '`adblock` 0.15.10 is out ([releases](https://github.com/brave/adblock-rust/releases)), and Clair has 0.14.0.'"$none"
index adblock 0.14.0 0.15.0-beta.1 0.15.0:yanked 0.13.12
run
prints "a pre-release, a withdrawn and an older version aren't news" "$newest$none"

asked "a request has a time limit" "--max-time 15"
if grep -q -- --retry "$work/curl.log"; then fail "no retry, whose wait has no limit"; else echo "ok       no retry, whose wait has no limit"; fi

index adblock 0.15.0-beta.1 0.15.0 0.14.0
printf '[adblock]\nversion = 0.15.0-beta.1\n[phf]\nversion = 0.11.3\n' >"$work/beta.ini"
run "$work/beta.ini"
# shellcheck disable=SC2016
prints "a release is newer than its own pre-release" '`adblock` 0.15.0 is out ([releases](https://github.com/brave/adblock-rust/releases)), and Clair has 0.15.0-beta.1.'"$none"

quiet
index phf 0.11.3:yanked
echo '{"results":[{},{"vulns":[{"id":"RUSTSEC-2026-0002"},{"id":"GHSA-aaaa-bbbb-cccc"}]}]}' >"$work/osv"
run
# shellcheck disable=SC2016
prints "a withdrawn crate, and its advisories on one line" "$newest"' `phf` 0.11.3 was withdrawn from crates.io. `phf` 0.11.3 has an advisory: [GHSA-aaaa-bbbb-cccc](https://osv.dev/vulnerability/GHSA-aaaa-bbbb-cccc), [RUSTSEC-2026-0002](https://osv.dev/vulnerability/RUSTSEC-2026-0002).'

echo '{"results":[{},{"vulns":[{"id":"a](https://x.test)"}]}]}' >"$work/osv"
run
refuses "an advisory's ID with Markdown in it"
echo '{"results":[{}]}' >"$work/osv"
run
refuses "a missing answer from OSV.dev"
echo '{"results":[{},null]}' >"$work/osv"
run
refuses "an empty answer in place of a crate's"
echo '{"results":[{},{"vulns":"none"}]}' >"$work/osv"
run
refuses "advisories that aren't a list"
echo '{"results":[{},{"vulns":null}]}' >"$work/osv"
run
refuses "advisories that are nothing"
: >"$work/osv"
run
refuses "no answer from OSV.dev"
quiet
index phf 0.12.0
run
refuses "a pinned version the index lacks"
echo "<html>" >"$work/index/phf"
run
refuses "a page in place of the index"
printf '[adblock]\n[phf]\nversion = 0.11.3\n' >"$work/bad.ini"
run "$work/bad.ini"
refuses "a crate with no version"
printf '[phf]\nversion = 0.11.3\n' >"$work/bad.ini"
quiet
run "$work/bad.ini"
refuses "a file without adblock"

# The real file's crates are read, all of them.
crates="$(dirname "$script")/../../engine/crates.ini"
number="$(grep -c '^\[' "$crates")"
for name in $(sed -n 's/^\[\(.*\)\]$/\1/p' "$crates"); do
  index "$name" "$(sed -n "/^\[$name\]$/,/^version/s/^version = //p" "$crates")"
done
jq -n --argjson n "$number" '{results: [range($n) | {}]}' >"$work/osv"
run "$crates"
if [[ "$status" == 0 ]] && grep -qF "None of the $number pinned crates" "$work/out"; then
  echo "ok       engine/crates.ini"
else
  fail "engine/crates.ini"
fi

if ((failures > 0)); then
  echo "$failures failed"
  exit 1
fi
echo "All passed"
