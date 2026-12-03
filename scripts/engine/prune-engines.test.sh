#!/bin/bash
# Tests for prune-engines.sh, on a copy of it in a scratch repository, beside
# a stand-in engine-key.sh that prints a commit's key.txt, with a fake gh that
# serves releases, main's head and open pull requests.

set -uo pipefail

source_script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/prune-engines.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

repo="$work/repo"
git init -q "$repo"
git -C "$repo" config user.name test
git -C "$repo" config user.email test@example.com
git -C "$repo" config commit.gpgsign false
mkdir -p "$repo/scripts/engine"
cp "$source_script" "$repo/scripts/engine/prune-engines.sh"
# stand_in_key_script: writes the checkout's engine-key.sh.
stand_in_key_script() {
  cat >"$repo/scripts/engine/engine-key.sh" <<'KEY'
#!/bin/bash
cat "${1:-.}/key.txt"
KEY
  chmod +x "$repo/scripts/engine/engine-key.sh"
}
stand_in_key_script

# commit <key>: commits a tree whose engine key is <key>, printing the hash.
# An empty key makes engine-key.sh fail.
commit() {
  if [[ -n "$1" ]]; then echo "$1" >"$repo/key.txt"; else rm -f "$repo/key.txt"; fi
  git -C "$repo" add -A
  git -C "$repo" commit -q --allow-empty -m "key ${1:-none}"
  git -C "$repo" rev-parse HEAD
}

# Releases k1 (published first) to k9 (published last), listed in no order,
# and one draft. They share one createdAt, as releases whose tags point at the
# same commit do.
releases="$(for i in 4 9 1 6 3 8 2 7 5; do
  printf '{"tagName":"chromium-engine-k%s","createdAt":"2026-11-01T00:00:00Z","publishedAt":"2026-11-0%sT00:00:00Z","isDraft":false},' "$i" "$i"
done)"
releases="[${releases}{\"tagName\":\"chromium-engine-kd\",\"createdAt\":\"2026-11-01T00:00:00Z\",\"publishedAt\":null,\"isDraft\":true},{\"tagName\":\"v0.1.0\",\"createdAt\":\"2026-10-01T00:00:00Z\",\"publishedAt\":\"2026-10-01T00:00:00Z\",\"isDraft\":false}]"

mkdir "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_GH_LOG"
# FAKE_FAIL is a pattern for the calls that fail.
# shellcheck disable=SC2053
[[ "$1 $2" != ${FAKE_FAIL:-none} ]] || exit 1
jq_arg() { while (( $# > 0 )); do [[ "$1" == --jq ]] && { echo "$2"; return; }; shift; done; }
case "$1 $2" in
  "release list") jq -r "$(jq_arg "$@")" <<<"$FAKE_RELEASES" ;;
  "release delete") ;;
  "api repos/o/r/branches/main") echo "$FAKE_MAIN" ;;
  "api repos/o/r/pulls?state=open&per_page=100") jq -r "$(jq_arg "$@")" <<<"${FAKE_PRS:-[]}" ;;
  *) exit 1 ;;
esac
FAKE
chmod +x "$work/bin/gh"

run() {
  : >"$work/log"
  (cd "$repo" && PATH="$work/bin:$PATH" FAKE_GH_LOG="$work/log" FAKE_RELEASES="$releases" \
    GH_REPO=o/r ./scripts/engine/prune-engines.sh "$@" >"$work/out" 2>"$work/err")
}

# pulls <number> <sha>...: prints open pull requests as the REST API lists them.
pulls() {
  local out=""
  while (( $# > 0 )); do
    out+="${out:+,}{\"number\":$1,\"head\":{\"sha\":\"$2\"}}"
    shift 2
  done
  echo "[$out]"
}

check_exit() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $actual, expected $expected"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

# check_deleted <name> <keys...>: exactly these engines were deleted, from
# $engine_repo.
engine_repo=o/r
check_deleted() {
  local name="$1" expected actual
  shift
  expected="$(printf "release delete chromium-engine-%s --repo $engine_repo --cleanup-tag --yes\\n" "$@" | sort)"
  [[ $# -gt 0 ]] || expected=""
  actual="$(grep '^release delete' "$work/log" | sort)"
  if [[ "$actual" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: deleted"
    echo "$actual"
    echo "expected"
    echo "$expected"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

# check_log <name> <pattern>: gh was called with a line matching <pattern>.
check_log() {
  local name="$1" pattern="$2"
  if grep -qE -- "$pattern" "$work/log"; then
    echo "ok       $name"
  else
    echo "FAIL     $name: no gh call matching '$pattern'"
    cat "$work/log"
    failures=$((failures + 1))
  fi
}

check_out() {
  local name="$1" pattern="$2"
  if grep -qE -- "$pattern" "$work/out"; then
    echo "ok       $name"
  else
    echo "FAIL     $name: no line matching '$pattern'"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

main_new="$(commit k9)"
main_old="$(commit k2)"
pr_old="$(commit k3)"
no_key="$(commit "")"
# A pull request whose own engine-key.sh prints another key and leaves a mark.
cat >"$repo/scripts/engine/engine-key.sh" <<KEY
#!/bin/bash
touch "$work/marker"
echo k1
KEY
pr_own_script="$(commit k3)"
stand_in_key_script
commit k9 >/dev/null
export FAKE_MAIN="$main_new"

# The 5 newest stay; the rest go, with their tags. Drafts and app releases stay.
run
check_exit "a prune succeeds" 0 $?
check_deleted "it deletes all but the 5 published last" k1 k2 k3 k4
check_out "it reports the count" "^Kept 5 engine\(s\); deleted 4$"

# --keep changes how many stay.
run --keep 7
check_deleted "--keep 7 keeps 7" k1 k2

# Engines main or an open pull request needs stay, however old.
FAKE_MAIN="$main_old" FAKE_PRS="$(pulls 12 "$pr_old")" run
check_deleted "main's and open pull requests' engines stay" k1 k4
check_out "it says main needs k2" "^keep +chromium-engine-k2 \(needed by main\)$"
check_out "it says #12 needs k3" "^keep +chromium-engine-k3 \(needed by #12\)$"
check_out "it names main's head and its engine" "^need +chromium-engine-k2 \(main at ${main_old:0:7}\)$"
check_out "it names each pull request's head and its engine" "^need +chromium-engine-k3 \(#12 at ${pr_old:0:7}\)$"

# A dry run deletes nothing.
FAKE_MAIN="$main_old" run --dry-run
check_deleted "a dry run deletes nothing"
check_out "a dry run says what it would delete" "^Kept 6 engine\(s\); would delete 3$"

# A pull request's key comes from the checkout's engine-key.sh, run on the
# pull request's files. Its own copy never runs.
FAKE_PRS="$(pulls 15 "$pr_own_script")" run
check_deleted "a pull request's key comes from the checkout's script" k1 k2 k4
check_out "it says #15 needs k3" "^keep +chromium-engine-k3 \(needed by #15\)$"
if [[ ! -e "$work/marker" ]]; then
  echo "ok       a pull request's engine-key.sh never runs"
else
  echo "FAIL     a pull request's engine-key.sh never runs"
  failures=$((failures + 1))
fi

# Without --engine-repo, the engines are in GH_REPO.
check_log "the releases are listed in GH_REPO" "^release list --repo o/r "

# --engine-repo names where the engines are; main and the pull requests are
# still read from GH_REPO.
engine_repo=e/n
FAKE_MAIN="$main_old" FAKE_PRS="$(pulls 12 "$pr_old")" run --engine-repo e/n
check_exit "a prune of another repository succeeds" 0 $?
check_log "--engine-repo lists that repository's releases" "^release list --repo e/n "
check_deleted "--engine-repo deletes from that repository" k1 k4
check_log "main is read from GH_REPO" "^api repos/o/r/branches/main "
check_log "the pull requests are read from GH_REPO" "^api repos/o/r/pulls\?state=open&per_page=100 --paginate "
if ! grep -qE -- "--repo o/r|repos/e/n" "$work/log"; then
  echo "ok       neither repository gets the other's calls"
else
  echo "FAIL     neither repository gets the other's calls"
  cat "$work/log"
  failures=$((failures + 1))
fi
engine_repo=o/r

# A key that can't be worked out doesn't stop the prune.
FAKE_PRS="$(pulls 13 "$no_key" 14 0123456789abcdef0123456789abcdef01234567)" run
check_exit "an unknown key doesn't stop the prune" 0 $?
check_deleted "the prune goes on" k1 k2 k3 k4
if grep -q "#13" "$work/err" && grep -q "#14" "$work/err"; then
  echo "ok       it warns about each key it can't work out"
else
  echo "FAIL     it warns about each key it can't work out"
  cat "$work/err"
  failures=$((failures + 1))
fi
if [[ -z "$(git -C "$repo" worktree list | sed 1d)" ]]; then
  echo "ok       it removes its worktrees"
else
  echo "FAIL     it removes its worktrees"
  git -C "$repo" worktree list
  failures=$((failures + 1))
fi

# Without main's key, nothing is deleted: main's engine could be an old one.
FAKE_MAIN="$no_key" run
check_exit "a main whose key can't be worked out exits 2" 2 $?
check_deleted "nothing is deleted without main's key"
FAKE_MAIN=0123456789abcdef0123456789abcdef01234567 run
check_exit "a main that can't be fetched exits 2" 2 $?
check_deleted "nothing is deleted when main can't be fetched"

# Nor when main's head has another engine-key.sh than the checkout's: the keys
# would not be main's.
FAKE_MAIN="$pr_own_script" run
check_exit "a main with another engine-key.sh exits 2" 2 $?
check_deleted "nothing is deleted when the key script is not main's"
if [[ ! -e "$work/marker" ]]; then
  echo "ok       main's other engine-key.sh never runs"
else
  echo "FAIL     main's other engine-key.sh never runs"
  failures=$((failures + 1))
fi

# gh failures stop it before anything is deleted.
FAKE_FAIL="release list" run
check_exit "a failed release list exits 2" 2 $?
FAKE_FAIL="api repos/o/r/pulls*" run
check_exit "a failed pull request list exits 2" 2 $?
check_deleted "nothing is deleted when it can't list the pull requests"
FAKE_FAIL="api repos/o/r/branches/main" run
check_exit "a failed read of main's head exits 2" 2 $?
check_deleted "nothing is deleted when it can't read main's head"

# Bad input is refused.
run --keep 0
check_exit "a zero keep is refused" 2 $?
run --keep "5 --repo x"
check_exit "a keep with options in it is refused" 2 $?
for bad in "" engine e/n/x "e/n --yes" "e/n;x" "-e/n"; do
  run --engine-repo "$bad"
  check_exit "the engine repository '$bad' is refused" 2 $?
  if [[ ! -s "$work/log" ]]; then
    echo "ok       gh isn't called for '$bad'"
  else
    echo "FAIL     gh isn't called for '$bad'"
    cat "$work/log"
    failures=$((failures + 1))
  fi
done
run --engine-repo
check_exit "--engine-repo without a value is refused" 2 $?
(cd "$repo" && PATH="$work/bin:$PATH" FAKE_GH_LOG="$work/log" ./scripts/engine/prune-engines.sh >/dev/null 2>&1)
check_exit "a missing GH_REPO is refused" 2 $?

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
