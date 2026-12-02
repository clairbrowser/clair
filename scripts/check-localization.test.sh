#!/bin/bash
# Tests for check-localization.sh, one fixture per scenario of build-pipeline's
# "Merge gate keeps the native layer's text translatable", with stand-in
# sources, catalogs and .stringsdata, and the real xcstringstool.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/check-localization.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "ok       $1"; }
fail() {
  echo "FAIL     $1"
  sed 's/^/         | /' "$work/out"
  failures=$((failures + 1))
}

# fixture: an empty source folder, catalog and derived data folder.
fixture() {
  rm -rf "$work/src" "$work/dd"
  mkdir -p "$work/src" "$work/dd/Build/Intermediates.noindex/ClairUI.build/Debug/ClairUI.build/Objects-normal/arm64"
  catalog '{}'
  strings_used
}

# source <file> <text>: a Swift source file.
source_file() {
  printf '%s\n' "$2" >"$work/src/$1"
}

# catalog <strings JSON>: the committed catalog, in Xcode's layout.
catalog() {
  printf '{\n  "sourceLanguage" : "en",\n  "strings" : %s,\n  "version" : "1.1"\n}\n' "$1" >"$work/src/Localizable.xcstrings"
}

# strings_used <key> <comment> ...: the build's .stringsdata, listing what
# the source looks up. An empty comment leaves it out.
strings_used() {
  local entries="" key comment
  while (($# > 0)); do
    key="$1" comment="$2"
    shift 2
    [[ -z "$entries" ]] || entries+=","
    entries+="{\"key\":\"$key\",\"location\":{\"startingColumn\":1,\"startingLine\":1}"
    [[ -z "$comment" ]] || entries+=",\"comment\":\"$comment\""
    entries+="}"
  done
  printf '{"source":"%s","tables":{"Localizable":[%s]},"version":1}\n' "$work/src/A.swift" "$entries" \
    >"$work/dd/Build/Intermediates.noindex/ClairUI.build/Debug/ClairUI.build/Objects-normal/arm64/A.stringsdata"
}

run() {
  "$script" --source "$work/src" --derived-data "$work/dd" "$@" >"$work/out" 2>&1
}

# expect <name> <exit> [<text the output has>]...
expect() {
  local name="$1" expected="$2" status="$3" text
  shift 3
  if [[ "$status" != "$expected" ]]; then
    fail "$name: exit $status, expected $expected"
    return
  fi
  for text in "$@"; do
    if ! grep -qF -- "$text" "$work/out"; then
      fail "$name: no '$text'"
      return
    fi
  done
  pass "$name"
}

good_catalog='{
    "Close Tab" : {
      "comment" : "Tab menu item."
    }
  }'

# A converted file, the shapes every check must let through.
fixture
source_file A.swift 'import SwiftUI
let close = String(localized: "Close Tab", bundle: #bundle, comment: "Tab menu item.")
struct V: View {
  var body: some View {
    Text(verbatim: "Example Domain")
    Button {} label: { Text(close) }
    Button("") {}
    // Button("In a comment") is not code.
    let note = "Button(\"Inside a string\") is not code either."
    Toggle(isOn: .constant(true)) { Text(close) }
  }
}'
catalog "$good_catalog"
strings_used "Close Tab" "Tab menu item."
run
expect "a converted source passes" 0 $? "translatable"

# Scenario: A lookup that would miss the catalog.
fixture
source_file A.swift 'let a = String(localized: "Close Tab", bundle: #bundle, comment: "Tab menu item.")
let b = String(
  localized: "Copy Link",
  comment: "Tab menu item.")
let c = Text("Hello")
let d = Text("Hi \(String(localized: "x", bundle: #bundle))")'
catalog "$good_catalog"
strings_used "Close Tab" "Tab menu item."
run
expect "a lookup without the bundle fails, naming the file and line" 1 $? \
  "src/A.swift:2: String(localized: doesn't name" "src/A.swift:5: Text(" "src/A.swift:6: Text("
if grep -q "A.swift:1:" "$work/out"; then fail "a lookup with the bundle isn't named"; else pass "a lookup with the bundle isn't named"; fi

fixture
source_file A.swift 'let a = String(
  localized: "Its \(count) tabs will close.",
  bundle: #bundle,
  comment: "Delete Space dialog.")
let b = AttributedString(localized: """
  Made with [Chromium](\(url)).
  """, bundle: #bundle, comment: "About window.")'
run
if grep -q "doesn't name" "$work/out"; then fail "lookups across lines with interpolations pass"; else pass "lookups across lines with interpolations pass"; fi

# Scenario: Literal text in a view.
fixture
source_file A.swift 'import SwiftUI
struct V: View {
  var body: some View {
    Button("Done") {}
    Image(systemName: "x").help("Close")
    Button("") {}
  }
}
let item = NSMenuItem(title: "Copy URL", action: nil, keyEquivalent: "")
let blank = NSMenuItem(title: "", action: nil, keyEquivalent: "")
let long = NSMenuItem(
  title: """
    Copy URL
    """, action: nil, keyEquivalent: "")
let raw = NSMenu(title: #"""
  Tabs
  """#)
let blankLong = NSMenuItem(title: """
  """, action: nil, keyEquivalent: "")
let rawBlank = NSMenu(title: #""#)'
run
status=$?
expect "a plain literal in a control fails, naming the file and line" 1 "$status" \
  "src/A.swift:4: Button( takes a plain literal" "src/A.swift:5: .help(" "src/A.swift:9: NSMenuItem(title:"
expect "a multiline or raw literal fails too" 1 "$status" "src/A.swift:11: NSMenuItem(title:" "src/A.swift:15: NSMenu(title:"
if grep -qE "A.swift:(6|10|18|20):" "$work/out"; then fail "an empty literal passes"; else pass "an empty literal passes"; fi

# Scenario: A string the catalog doesn't list.
fixture
catalog "$good_catalog"
strings_used "Close Tab" "Tab menu item." "Copy Link" "Tab menu item."
run
expect "a string the catalog doesn't list fails, naming it" 1 $? 'not in the catalog: "Copy Link"'

# Scenario: A string the source no longer uses.
fixture
catalog '{
    "Close Tab" : {
      "comment" : "Tab menu item."
    },
    "Old Item" : {
      "comment" : "Tab menu item."
    }
  }'
strings_used "Close Tab" "Tab menu item."
run
expect "a string the source no longer uses fails, naming it" 1 $? 'not in the source: "Old Item"'

catalog '{
    "Close Tab" : {
      "comment" : "Tab menu item."
    },
    "Its %lld tabs" : {
      "comment" : "Delete Space dialog.",
      "localizations" : {
        "en" : {
          "variations" : {
            "plural" : {
              "one" : { "stringUnit" : { "state" : "translated", "value" : "Its tab" } },
              "other" : { "stringUnit" : { "state" : "translated", "value" : "Its %lld tabs" } }
            }
          }
        }
      }
    }
  }'
run
expect "an unused string with plural forms fails too, naming it" 1 $? 'not in the source: "Its %lld tabs"'

# Scenario: A string without a comment.
fixture
catalog '{
    "Close Tab" : {

    }
  }'
strings_used "Close Tab" ""
run
expect "a string without a comment fails, naming it" 1 $? 'no comment: "Close Tab"'

# A comment changed in the source.
fixture
catalog "$good_catalog"
strings_used "Close Tab" "A tab's menu item."
run
expect "a comment changed in the source fails, naming the string" 1 $? 'out of date: "Close Tab"'

# Scenario: An untranslated string.
fixture
catalog '{
    "Close Tab" : {
      "comment" : "Tab menu item.",
      "localizations" : {
        "fr" : {
          "stringUnit" : {
            "state" : "translated",
            "value" : "Fermer"
          }
        }
      }
    },
    "Copy Link" : {
      "comment" : "Tab menu item."
    }
  }'
strings_used "Close Tab" "Tab menu item." "Copy Link" "Tab menu item."
run
expect "a string without a French translation passes" 0 $? "translatable"

# --write syncs the catalog, as an Xcode build does.
fixture
catalog "$good_catalog"
strings_used "Close Tab" "Tab menu item." "Copy Link" "Tab menu item."
run --write
expect "--write adds what the source uses" 0 $?
if grep -q '"Copy Link"' "$work/src/Localizable.xcstrings"; then pass "--write writes the catalog"; else fail "--write writes the catalog"; fi

# Bad input.
fixture
"$script" --source "$work/src" >"$work/out" 2>&1
expect "no derived data folder exits 2" 2 $? "--derived-data is required"
rm "$work/dd/Build/Intermediates.noindex/ClairUI.build/Debug/ClairUI.build/Objects-normal/arm64/A.stringsdata"
run
expect "derived data without ClairUI's strings exits 2" 2 $? "build ClairUI first"
"$script" --bogus >"$work/out" 2>&1
expect "an unknown argument exits 2" 2 $? "unknown argument"

if ((failures > 0)); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
