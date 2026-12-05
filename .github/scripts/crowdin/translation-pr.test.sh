#!/bin/bash
# Tests for translation-pr.sh, with a bare repository as the remote, a clone of
# its main as the run's checkout, and a fake gh that serves the open pull
# requests and records what the script changes.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/translation-pr.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
state="$work/gh"
catalog=native/ClairUI/Localizable.xcstrings

mkdir "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_GH/log"
input=""
args=("$@")
for (( i = 0; i < ${#args[@]}; i++ )); do
  [[ "${args[i]}" == --input ]] && input="${args[i+1]}"
done
case "$*" in
  "api repos/o/r/pulls?state=open&head=o:l10n_crowdin&base=main&per_page=100") cat "$FAKE_GH/open.json" ;;
  "api -X POST repos/o/r/pulls --input "*) cp "$input" "$FAKE_GH/created.json"; echo '{"number": 401}' ;;
  "api -X PATCH repos/o/r/pulls/"*" --input "*) cp "$input" "$FAKE_GH/patched.json"; echo '{}' ;;
  "api -X POST repos/o/r/issues/"*"/comments --input "*) cp "$input" "$FAKE_GH/comment.json"; echo '{}' ;;
  *) echo "fake gh: unexpected: $*" >&2; exit 1 ;;
esac
FAKE
chmod +x "$work/bin/gh"

g() { git -c user.name=t -c user.email=t@example.com "$@"; }

# reset [<open pull request number>]: a remote whose main holds an English
# catalog, a fresh checkout of it, and that pull request open (or none).
reset() {
  rm -rf "$work/remote.git" "$work/seed" "$work/checkout" "$state"
  mkdir "$state"
  : >"$state/log"
  git init --quiet --bare --initial-branch=main "$work/remote.git"
  git init --quiet --initial-branch=main "$work/seed"
  mkdir -p "$work/seed/native/ClairUI"
  printf '{\n  "sourceLanguage" : "en",\n  "strings" : {\n    "Cancel" : {\n      "comment" : "Button."\n    }\n  },\n  "version" : "1.1"\n}\n' \
    >"$work/seed/$catalog"
  echo "readme" >"$work/seed/README.md"
  g -C "$work/seed" add -A
  g -C "$work/seed" commit --quiet -m "main"
  g -C "$work/seed" push --quiet "$work/remote.git" main
  git clone --quiet "$work/remote.git" "$work/checkout"
  if [[ -n "${1-}" ]]; then
    jq -n --argjson n "$1" '[{number: $n}]' >"$state/open.json"
  else
    echo '[]' >"$state/open.json"
  fi
}

# stale_branch: an older l10n_crowdin on the remote, as a previous sync left it.
stale_branch() {
  g -C "$work/seed" checkout --quiet -b old
  echo "old" >"$work/seed/old.txt"
  g -C "$work/seed" add -A
  g -C "$work/seed" commit --quiet -m "old translations"
  g -C "$work/seed" push --quiet "$work/remote.git" old:l10n_crowdin
}

# translate: what Crowdin's download writes, a French translation.
translate() {
  printf '{\n  "sourceLanguage" : "en",\n  "strings" : {\n    "Cancel" : {\n      "comment" : "Button.",\n      "localizations" : {\n        "fr" : {\n          "stringUnit" : {\n            "state" : "translated",\n            "value" : "Annuler"\n          }\n        }\n      }\n    }\n  },\n  "version" : "1.1"\n}\n' \
    >"$work/checkout/$catalog"
}

run() { # <downloaded: true|false>
  rm -f "$state/created.json" "$state/patched.json" "$state/comment.json"
  (cd "$work/checkout" && PATH="$work/bin:$PATH" FAKE_GH="$state" GH_REPO=o/r GH_TOKEN=app-token \
    BOT_NAME='clair-translations[bot]' BOT_EMAIL='1+clair-translations[bot]@users.noreply.github.com' \
    DOWNLOADED="$1" LANGUAGES="fr pt-BR" TRANSLATION_REMOTE="$work/remote.git" \
    "$script" >"$work/out" 2>"$work/err")
  status=$?
}

pass() { echo "ok       $1"; }
fail() {
  echo "FAIL     $1"
  echo "--- out"; cat "$work/out"; echo "--- err"; cat "$work/err"; echo "--- gh"; cat "$state/log"
  failures=$((failures + 1))
}
check() { # <name> <condition>...
  local name="$1"
  shift
  if "$@"; then pass "$name"; else fail "$name"; fi
}

# json <filter> <file>: the filter holds for the file.
json() { jq -e "$1" "$2" >/dev/null; }

remote_branch() { git -C "$work/remote.git" rev-parse --verify --quiet "refs/heads/l10n_crowdin"; }
main_commit() { git -C "$work/remote.git" rev-parse refs/heads/main; }

# The pushed branch is one commit on main, by the bot, changing only the catalog.
branch_is_one_commit_on_main() {
  local tip
  tip="$(remote_branch)" || return 1
  [[ "$(git -C "$work/remote.git" rev-parse "$tip^")" == "$(main_commit)" ]] &&
    [[ "$(git -C "$work/remote.git" log -1 --format='%an|%s' "$tip")" == "clair-translations[bot]|chore(l10n): update translations from Crowdin" ]] &&
    [[ "$(git -C "$work/remote.git" diff --name-only "$tip^" "$tip")" == "$catalog" ]] &&
    grep -q '"Annuler"' < <(git -C "$work/remote.git" show "$tip:$catalog")
}

# A changed catalog with no open pull request.
reset
translate
run true
check "a changed catalog opens a pull request" [ "$status" = 0 ]
check "  from one commit on main, by the bot, with the catalog alone" branch_is_one_commit_on_main
check "  titled in Conventional Commits, from l10n_crowdin into main" \
  json '.title == "chore(l10n): update translations from Crowdin" and .head == "l10n_crowdin" and .base == "main"' "$state/created.json"
check "  naming the languages" json '.body | contains("`fr`, `pt-BR`")' "$state/created.json"
check "  leaving main alone" [ "$(git -C "$work/remote.git" log --format=%s main)" = "main" ]
check "  with the token never on a command line" bash -c "! grep -q app-token '$state/log' '$work/out' '$work/err'"

# A changed catalog with one open: the branch is rebuilt on main, the pull
# request edited, and no second one opened.
reset 400
stale_branch
translate
run true
check "a changed catalog with one open updates it" [ "$status" = 0 ]
check "  rebuilding the branch on the current main" branch_is_one_commit_on_main
check "  editing that pull request" json '.title == "chore(l10n): update translations from Crowdin"' "$state/patched.json"
check "  without opening another" [ ! -e "$state/created.json" ]
check "  and the edit was to #400" grep -q 'api -X PATCH repos/o/r/pulls/400 ' "$state/log"

# An unchanged catalog with one open: closed with a comment, branch deleted.
reset 400
stale_branch
run true
check "an unchanged catalog closes the open pull request" [ "$status" = 0 ]
check "  with a comment saying main has everything" json '.body | contains("nothing that main")' "$state/comment.json"
check "  as closed" json '.state == "closed"' "$state/patched.json"
check "  and deletes the branch" bash -c "! git -C '$work/remote.git' rev-parse --verify --quiet refs/heads/l10n_crowdin"

# An unchanged catalog with none open.
reset
run true
check "an unchanged catalog with none open does nothing" [ "$status" = 0 ]
check "  calling nothing but the list" [ "$(wc -l <"$state/log" | tr -d ' ')" = 1 ]

# A leftover branch without a pull request is deleted too.
reset
stale_branch
run true
check "a leftover branch without a pull request is deleted" \
  bash -c "! git -C '$work/remote.git' rev-parse --verify --quiet refs/heads/l10n_crowdin"

# A skipped download counts as unchanged, even if the catalog differs.
reset 400
stale_branch
translate
run false
check "a skipped download closes the open pull request" [ "$status" = 0 ]
check "  saying no language is listed" json '.body | contains("No language is listed")' "$state/comment.json"
check "  and pushes nothing" bash -c "! git -C '$work/remote.git' rev-parse --verify --quiet refs/heads/l10n_crowdin"

# A change outside the catalog fails without pushing.
reset
translate
echo "stray" >"$work/checkout/stray.txt"
run true
check "a change outside the catalog fails" [ "$status" = 1 ]
check "  naming it" grep -q "stray.txt" "$work/err"
check "  without pushing or calling GitHub" bash -c "! git -C '$work/remote.git' rev-parse --verify --quiet refs/heads/l10n_crowdin && [ ! -s '$state/log' ]"

# Two open pull requests from the branch fail.
reset
jq -n '[{number: 400}, {number: 402}]' >"$state/open.json"
translate
run true
check "two open pull requests fail" [ "$status" = 1 ]

# Bad input.
reset
(cd "$work/checkout" && PATH="$work/bin:$PATH" FAKE_GH="$state" GH_REPO=o/r GH_TOKEN=t BOT_NAME='b[bot]' \
  BOT_EMAIL='1+b[bot]@users.noreply.github.com' DOWNLOADED=maybe "$script" >"$work/out" 2>"$work/err")
check "DOWNLOADED must be true or false" [ $? = 1 ]
(cd "$work/checkout" && PATH="$work/bin:$PATH" FAKE_GH="$state" GH_REPO=o/r GH_TOKEN=t BOT_NAME='b[bot]' \
  BOT_EMAIL='1+b[bot]@users.noreply.github.com' DOWNLOADED=true LANGUAGES='fr; rm' "$script" >"$work/out" 2>"$work/err")
check "LANGUAGES is checked" [ $? = 1 ]

if ((failures > 0)); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
