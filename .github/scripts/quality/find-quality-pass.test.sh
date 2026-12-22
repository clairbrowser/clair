#!/bin/bash
# Tests for find-quality-pass.sh, with a fake gh that records its call and prints
# the run it is told to.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/find-quality-pass.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
sha="0123456789abcdef0123456789abcdef01234567"
other="89abcdef0123456789abcdef0123456789abcdef"
url="https://github.com/clairbrowser/clair/actions/runs/1"

mkdir "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_GH_LOG"
[[ "${FAKE_FAIL-}" != 1 ]] || exit 1
printf '%s' "${FAKE_RUN-}"
FAKE
chmod +x "$work/bin/gh"

# run <arguments...>: sets $status and $out.
run() {
  : >"$work/log"
  out="$(PATH="$work/bin:$PATH" FAKE_GH_LOG="$work/log" "$script" "$@" 2>"$work/err")"
  status=$?
}

# check <name> <expected exit> [<expected output>]
check() {
  if [[ "$status" == "$2" && "$out" == "${3-}" ]]; then
    echo "ok       $1"
  else
    echo "FAIL     $1: exit $status with '$out', expected $2 with '${3-}'"
    cat "$work/err"
    failures=$((failures + 1))
  fi
}

FAKE_RUN="$sha $url" run --commit "$sha"
check "a successful run on the commit passes, and its URL is printed" 0 "$url"
if grep -qxF -- "run list --workflow quality.yml --commit $sha --status success --limit 1 --json headSha,url --jq .[] | \"\\(.headSha) \\(.url)\"" "$work/log"; then
  echo "ok       it asks only for successful quality.yml runs on that commit"
else
  echo "FAIL     it asks only for successful quality.yml runs on that commit:"
  cat "$work/log"
  failures=$((failures + 1))
fi

FAKE_RUN="" run --commit "$sha"
check "no run on the commit doesn't pass" 1
FAKE_RUN="$other $url" run --commit "$sha"
check "a run on another commit doesn't pass, even if gh lists it" 1
FAKE_RUN="$sha" run --commit "$sha"
check "a run without a URL doesn't pass" 1
FAKE_RUN="$sha not-a-url" run --commit "$sha"
check "a run whose URL isn't one doesn't pass" 1

FAKE_FAIL=1 FAKE_RUN="$sha $url" run --commit "$sha"
check "a failed gh is an error, not a pass" 2

run
check "a missing commit is refused" 2
run --commit
check "an empty commit is refused" 2
run --commit HEAD
check "a ref is refused" 2
run --commit "${sha:0:7}"
check "a short hash is refused" 2
run --commit "$sha" --limit 5
check "an unknown option is refused" 2
if [[ ! -s "$work/log" ]]; then
  echo "ok       bad input calls no gh"
else
  echo "FAIL     bad input calls no gh"
  failures=$((failures + 1))
fi

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
