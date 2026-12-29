#!/bin/bash
# Tests for bundled-lists-pr.sh, with a bare repository as the remote, a clone of
# its main as the run's checkout, and a fake gh that serves pull requests and
# records what the script changes. Each case has a folder of its own.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/bundled-lists-pr.sh"
top="$(mktemp -d)"
trap 'rm -rf "${top:?}"' EXIT
failures=0
cases=0
folder=native/ContentBlocking

mkdir "$top/bin"
cat >"$top/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_GH/log"
input="${!#}"
case "$*" in
  "api repos/o/r/pulls?head=o:bundled-lists-update&base=main&state=open&per_page=1") cat "$FAKE_GH/open.json" ;;
  "api repos/o/r/pulls?head=o:bundled-lists-update&base=main&state=closed&"*) cat "$FAKE_GH/closed.json" ;;
  "api -X POST repos/o/r/pulls --input "*) cp "$input" "$FAKE_GH/created.json"; echo '{"number": 401}' ;;
  "api -X PATCH repos/o/r/pulls/400 --input "*) cp "$input" "$FAKE_GH/patched.json"; echo '{}' ;;
  "api -X POST repos/o/r/issues/400/comments --input "*) cp "$input" "$FAKE_GH/comment.json"; echo '{}' ;;
  *) echo "fake gh: unexpected: $*" >&2; exit 1 ;;
esac
FAKE
chmod +x "$top/bin/gh"

g() { git -c user.name=t -c user.email=t@example.com "$@"; }

# lists <dir> <uBlock version> <easylist version> <resource>=<content>...
lists() {
  local dir="$1" version="$2" easylist="$3"
  shift 3
  mkdir -p "$dir"
  printf '[Adblock Plus 2.0]\n! Version: %s\n' "$easylist" | tee "$dir/easylist.txt" >"$dir/easyprivacy.txt"
  echo '[{"include":["*://*/*"],"exclude":[],"params":["gclid"]}]' >"$dir/query-filter.json"
  echo "$version" >"$dir/ublock-version"
  printf '%s\n' "$@" | jq -Rn '[inputs | split("=") | {name: .[0], aliases: [], content: .[1]}]' >"$dir/resources.json"
}

# reset: a remote whose main has the files of 1.0.0, a fresh checkout, new files
# that differ in EasyList alone, and no pull request.
reset() {
  cases=$((cases + 1))
  work="$top/$cases"
  state="$work/gh"
  mkdir -p "$state"
  : >"$state/log"
  echo '[]' | tee "$state/open.json" >"$state/closed.json"
  git init --quiet --bare --initial-branch=main "$work/remote.git"
  git init --quiet --initial-branch=main "$work/seed"
  lists "$work/seed/$folder" 1.0.0 1 "kept.js=a" "changed.js=a" "gone.js=a"
  g -C "$work/seed" add -A
  g -C "$work/seed" commit --quiet -m "main"
  g -C "$work/seed" push --quiet "$work/remote.git" main
  git clone --quiet "$work/remote.git" "$work/checkout"
  lists "$work/fresh" 1.0.0 2 "kept.js=a" "changed.js=a" "gone.js=a"
}

newer() { lists "$work/fresh" 1.1.0 2 "kept.js=a" "changed.js=b" "added.js=a"; }

run() {
  local file
  git -C "$work/checkout" reset --quiet --hard origin/main
  for file in created patched comment; do : >"$state/$file.json"; done
  (cd "$work/checkout" && PATH="$top/bin:$PATH" FAKE_GH="$state" GH_REPO=o/r GH_TOKEN=app-token \
    BOT_NAME='clair-engine-update[bot]' BOT_EMAIL='1+clair-engine-update[bot]@users.noreply.github.com' \
    BUNDLED_LISTS_REMOTE="$work/remote.git" "$script" "$work/fresh" >"$work/out" 2>&1)
  status=$?
}

# pull <file> <number> <merged_at> [<commit>]: a pull request, whose commit is
# the branch's unless one is given.
pull() {
  jq -n --argjson n "$2" --argjson merged "$3" '[{number: $n, body: "Edited since", merged_at: $merged}]' >"$state/$1.json"
  git -C "$work/remote.git" update-ref "refs/pull/$2/head" "${4:-$(branch_tip)}"
}
forget_branch() { git -C "$work/remote.git" update-ref -d refs/heads/bundled-lists-update; }

check() {
  local name="$1"
  shift
  if "$@"; then
    echo "ok       $name"
  else
    echo "FAIL     $name"
    cat "$work/out" "$state/log"
    failures=$((failures + 1))
  fi
}
says() { jq -e --arg text "$1" '.body | contains($text)' "$state/${2:-created}.json" >/dev/null; }
made() { [[ -s "$state/$1.json" ]]; }
branch_tip() { git -C "$work/remote.git" rev-parse --verify --quiet refs/heads/bundled-lists-update; }
no_branch() { ! branch_tip >/dev/null; }
changed_nothing() { ! made created && ! made patched && no_branch; }
silent() { [[ "$status" == 0 ]] && changed_nothing; }
refused() { [[ "$status" == 1 ]] && changed_nothing; }
one_commit_on_main() {
  local tip others
  tip="$(branch_tip)" || return 1
  others="$(git -C "$work/remote.git" diff --name-only "$tip^" "$tip" | grep -v "^$folder/")"
  [[ "$(git -C "$work/remote.git" rev-parse "$tip^")" == "$(git -C "$work/remote.git" rev-parse main)" ]] &&
    [[ "$(git -C "$work/remote.git" log -1 --format='%an|%s' "$tip")" == "clair-engine-update[bot]|build(native): refresh the bundled content blocking files" ]] &&
    [[ -z "$others" && "$(git -C "$work/remote.git" show "$tip:$folder/ublock-version")" == 1.1.0 ]]
}
no_token() { ! grep -q app-token "$state/log" "$work/out"; }

reset
run
check "a newer EasyList alone opens nothing" silent

newer
# shellcheck disable=SC2016 # a name that would end the code around it
printf 'uBlock Origin 1.1.0:\n3 resources\nnot in this release: soon, bad`name, *\n' >"$work/fresh/summary.txt"
run
check "newer resources open a pull request" [ "$status" = 0 ]
check "  from one commit on main, by the bot, with these files alone" one_commit_on_main
check "  into main" jq -e '.head == "bundled-lists-update" and .base == "main"' "$state/created.json"
check "  naming both releases" says "1.0.0 → 1.1.0"
# shellcheck disable=SC2016
{
  check "  naming what was added" says '- Added: `added.js`'
  check "  what was removed" says '- Removed: `gone.js`'
  check "  and what changed" says '- Changed: `changed.js`'
  check "  naming what the lists want and the release lacks, but no odd name" says 'do nothing yet: `soon`.'
}
check "  leaving main alone" [ "$(git -C "$work/remote.git" log --format=%s main)" = main ]
check "  with the token never on a command line" no_token

pull open 400 null
tip="$(branch_tip)"
run
check "an open one with these versions is left alone" [ "$status:$(branch_tip)" = "0:$tip" ]
check "  its description too" [ ! -s "$state/patched.json" ]

echo '[{"include":["*://*/*"],"exclude":[],"params":["gclid","fbclid"]}]' >"$work/fresh/query-filter.json"
run
check "newer parameters rewrite the open one" says "tracking parameters:** changed" patched
check "  and rebuild its branch" [ "$(branch_tip)" != "$tip" ]
check "  without opening another" [ ! -s "$state/created.json" ]

reset
g -C "$work/seed" push --quiet "$work/remote.git" main:bundled-lists-update
pull open 400 null
run
check "once main has everything, the open one closes" jq -e '.state == "closed"' "$state/patched.json"
# shellcheck disable=SC2016
check "  with a comment" says '`main` has these files' comment
check "  and its branch goes" no_branch

reset
newer
run
declined="$(branch_tip)"
forget_branch
pull closed 399 null "$declined"
run
check "versions that were declined open nothing, whatever its description says now" silent
echo '[{"include":["*://*/*"],"exclude":[],"params":["gclid","fbclid"]}]' >"$work/fresh/query-filter.json"
run
check "newer ones than were declined open another" made created
newer
forget_branch
pull closed 399 '"2026-12-29T00:00:00Z"' "$declined"
run
check "a merged one declines nothing" made created

# refuses <what> <file> <text>: what comes from the job that runs others' code
# is checked.
refuses() {
  reset
  newer
  printf '%s\n' "$3" >"$work/fresh/$2"
  run
  check "refuses $1" refused
}
refuses "a page in a list's place" easyprivacy.txt "<html>"
refuses "parameters that aren't a list" query-filter.json "{}"
refuses "a version with more in it" ublock-version "1.1.0 and more"
refuses "a resource named with Markdown" resources.json '[{"name":"a](https://x.test)","content":""}]'
reset
newer
ln -sf "$work/seed/$folder/easylist.txt" "$work/fresh/easylist.txt"
run
check "refuses a link" refused
: >"$work/fresh/resources.json"
run
check "refuses an empty file" refused

if ((failures > 0)); then
  echo "$failures failed"
  exit 1
fi
echo "All passed"
