#!/bin/bash
# Tests for update-bundled-lists.sh and ublock-resources.mjs. Run directly:
# scripts/update-bundled-lists.test.sh
#
# The lists and uBlock Origin are small stand-ins in a folder, so it works
# offline.

set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
script="$root/scripts/update-bundled-lists.sh"

failures=0
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
mirror="$workdir/mirror"
export CLAIR_LISTS_MIRROR="file://$mirror/"

check() {
  local description="$1" condition="$2"
  if [[ "$condition" == "pass" ]]; then
    echo "ok       $description"
  else
    echo "FAIL     $description"
    failures=$((failures + 1))
  fi
}

expect() {
  local description="$1"
  shift
  if "$@" >/dev/null 2>&1; then check "$description" pass; else check "$description" fail; fi
}

# --- The stand-ins ---------------------------------------------------------------------
easylist="$mirror/easylist.to/easylist"
uassets="$mirror/ublockorigin.github.io/uAssets/filters"
mkdir -p "$easylist" "$uassets"
printf '[Adblock Plus 2.0]\n! Version: 202612280000\n! Title: EasyList\n||ads.test^\n' >"$easylist/easylist.txt"
printf '[Adblock Plus 2.0]\n! Version: 202612280100\n! Title: EasyPrivacy\n||tracker.test^\n' >"$easylist/easyprivacy.txt"
for list in filters.min unbreak.min quick-fixes.min privacy.min; do
  printf 'site.test##+js(set-it, a, 1)\nsite.test##+js(set-alias)\n' >"$uassets/$list.txt"
done
printf 'site.test##+js(trusted-set-it, a)\nsite.test##+js(from-the-future, a)\n' >"$uassets/annoyances-cookies.txt"

brave="$mirror/raw.githubusercontent.com/brave/adblock-lists/master/brave-lists"
mkdir -p "$brave"
echo '[{"include": ["*://*/*"], "exclude": ["https://*.site.test/a*"], "params": ["fbclid"]}]' >"$brave/query-filter.json"

ublock="$workdir/uBlock-1.2.3"
mkdir -p "$ublock/src/js/resources" "$ublock/src/web_accessible_resources"
echo '{"type": "module"}' >"$ublock/package.json"
cat >"$ublock/src/js/resources/scriptlets.js" <<'JS'
function sharedFn() { return 1; }
function setIt(name, value) { self[name] = sharedFn() + value; }
function trustedSetIt(name) { self[name] = sharedFn(); }
export const builtinScriptlets = [
  { name: 'shared.fn', fn: sharedFn },
  { name: 'set-it.js', aliases: [ 'set-alias.js' ], fn: setIt, dependencies: [ 'shared.fn' ] },
  { name: 'trusted-set-it.js', requiresTrust: true, fn: trustedSetIt, dependencies: [ 'shared.fn' ] },
];
JS
cat >"$ublock/src/js/redirect-resources.js" <<'JS'
export default new Map([
  [ 'noop.js', { alias: [ 'noopjs' ], data: 'text' } ],
  [ '1x1.gif', { alias: '1x1-transparent.gif', data: 'blob' } ],
  [ 'empty', { data: 'text' } ],
  [ 'click2load.html', { params: [ 'url' ] } ],
]);
JS
printf '(function(){})();' >"$ublock/src/web_accessible_resources/noop.js"
printf 'GIF89a' >"$ublock/src/web_accessible_resources/1x1.gif"
: >"$ublock/src/web_accessible_resources/empty"

# Packs the stand-in as the release <tag>.
pack() {
  local tags="$mirror/github.com/gorhill/uBlock/archive/refs/tags"
  mkdir -p "$tags"
  COPYFILE_DISABLE=1 tar -czf "$tags/$1.tar.gz" -C "$workdir" uBlock-1.2.3
}
pack 1.2.3
mkdir -p "$mirror/api.github.com/repos/gorhill/uBlock/releases"
echo '{"tag_name": "1.2.3", "name": "1.2.3"}' >"$mirror/api.github.com/repos/gorhill/uBlock/releases/latest"

# --- A refresh ---------------------------------------------------------------------------
out="$workdir/out"
output="$("$script" --out "$out" 2>&1)"
status=$?
[[ $status == 0 ]] || echo "$output"
expect "refreshes from the latest release" test "$status" = 0
expect "both lists are copied" cmp "$easylist/easylist.txt" "$out/easylist.txt"
expect "and EasyPrivacy is EasyPrivacy" cmp "$easylist/easyprivacy.txt" "$out/easyprivacy.txt"
expect "the tracking parameters are copied" cmp "$brave/query-filter.json" "$out/query-filter.json"
expect "the release is noted" grep -qx 1.2.3 "$out/ublock-version"
[[ "$output" == *"not in this release: from-the-future"* && "$output" != *"set-alias,"* ]] &&
  check "a scriptlet that the lists name and the release lacks is listed" pass ||
  check "a scriptlet that the lists name and the release lacks is listed" fail

# Whether a JavaScript condition holds of the resources, by name in `r`.
resources() {
  node -e '
    const r = Object.fromEntries(JSON.parse(require("fs").readFileSync(process.argv[1])).map((x) => [x.name, x]));
    const text = (x) => Buffer.from(x.content, "base64").toString();
    process.exit(eval(process.argv[2]) ? 0 : 1);' "$out/resources.json" "$1"
}
expect "a scriptlet has its alias, code and what it needs" resources \
  'r["set-it.js"].kind.mime === "application/javascript" && r["set-it.js"].aliases[0] === "set-alias.js" &&
   text(r["set-it.js"]).startsWith("function setIt(") && r["set-it.js"].dependencies[0] === "shared.fn" &&
   r["set-it.js"].permission === undefined'
expect "what scriptlets share can't be named by a list" resources 'r["shared.fn"].kind.mime === "fn/javascript"'
expect "a trusted scriptlet needs the permission" resources 'r["trusted-set-it.js"].permission === 1'
expect "a redirect resource has its type, aliases and content" resources \
  'r["1x1.gif"].kind.mime === "image/gif" && r["1x1.gif"].aliases[0] === "1x1-transparent.gif" && text(r["1x1.gif"]) === "GIF89a"'
expect "one with no extension is text" resources 'r["empty"].kind.mime === "text/plain" && r["empty"].content === ""'
expect "one that takes the request's address is left out" resources '!r["click2load.html"]'

# --- What is refused ---------------------------------------------------------------------
# Runs the script, which must fail with <message> and leave the folder as it was.
refuses() {
  local description="$1" message="$2" before after result
  shift 2
  before="$(cat "$out"/* | shasum)"
  result="$("$script" --out "$out" "$@" 2>&1)"
  status=$?
  after="$(cat "$out"/* | shasum)"
  if [[ $status != 0 && "$result" == *"$message"* && "$before" == "$after" ]]; then
    check "$description" pass
  else
    check "$description" fail
    echo "$result"
  fi
}

cp "$easylist/easyprivacy.txt" "$workdir/easyprivacy.txt"
printf '<!DOCTYPE html>\n<html>\n! Version: 1\n' >"$easylist/easyprivacy.txt"
refuses "a page in place of a list" "isn't a filter list"
rm "$easylist/easyprivacy.txt"
refuses "a list that can't be fetched" "can't fetch"
cp "$workdir/easyprivacy.txt" "$easylist/easyprivacy.txt"
cp "$brave/query-filter.json" "$workdir/query-filter.json"
echo '[{"include": ["*://*site.test"], "exclude": [], "params": ["fbclid"]}]' >"$brave/query-filter.json"
refuses "a pattern Clair can't read" "Clair can't read"
echo '[{"include": ["*://*/*#keep"], "exclude": [], "params": ["fbclid"]}]' >"$brave/query-filter.json"
refuses "a pattern with a fragment, which is never matched" "Clair can't read"
echo '[{"include": ["*://*/*"], "params": ["fbclid"]}]' >"$brave/query-filter.json"
refuses "a rule that lacks something" "Clair can't read"
echo '<!DOCTYPE html>' >"$brave/query-filter.json"
refuses "a page in place of the tracking parameters" "Clair can't read"
cp "$workdir/query-filter.json" "$brave/query-filter.json"
refuses "a tag that isn't a release's" "not a release" --ublock ../main
refuses "a release there isn't" "can't fetch" --ublock 9.9.9
# Not in place, which GNU sed and macOS's write differently.
sed "s/'shared.fn' \] },\$/'gone.fn' ] },/" "$ublock/src/js/resources/scriptlets.js" >"$workdir/scriptlets.js"
mv "$workdir/scriptlets.js" "$ublock/src/js/resources/scriptlets.js"
pack 1.2.4
refuses "a scriptlet that needs what there isn't" "needs gone.fn" --ublock 1.2.4

if (( failures > 0 )); then
  echo "$failures failed"
  exit 1
fi
echo "All passed"
