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

# fixture: an empty source folder, catalog and derived data folder, and a
# project with English only.
fixture() {
  rm -rf "$work/src" "$work/dd"
  mkdir -p "$work/src" "$work/dd/Build/Intermediates.noindex/ClairUI.build/Debug/ClairUI.build/Objects-normal/arm64"
  catalog '{}'
  strings_used
  supported
}

# supported <language>...: the project's "supported" languages besides Base,
# in project.xcproj's layout, trailing commas included.
supported() {
  local list='      "Base",\n' language
  for language in "$@"; do
    list+="      \"$language\",\n"
  done
  printf '{\n  "default-configuration": "Release",\n  "localizations": {\n    "development": "en",\n    "supported": [\n%b    ],\n  },\n  "files": [\n    "ClairUI/A.swift",\n  ],\n}\n' \
    "$list" >"$work/project.xcproj"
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
  "$script" --source "$work/src" --derived-data "$work/dd" --project "$work/project.xcproj" "$@" >"$work/out" 2>&1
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
    Text(verbatim: pageTitle)
    Text(verbatim: "/")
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
  localized: "Deleting it closes its \(count) tabs.",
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

# Scenarios: Text marked as shown verbatim, and Wording marked as shown
# verbatim.
fixture
source_file A.swift 'import SwiftUI
struct V: View {
  let title: String
  var body: some View {
    Text(verbatim: "Save")
    Text(verbatim: "/")
    Text(verbatim: title)
    Text(verbatim: " — \(title)")
    Text(verbatim: "\n")
    Text(verbatim: "12")
    Text(verbatim: "\u{2026}")
    Text(verbatim: "Page \(title)")
    Text(verbatim: "\(String(localized: "Close Tab", bundle: #bundle, comment: "Tab menu item."))")
    Text(verbatim: """
      Two lines
      """)
    Text(verbatim: #"保存"#)
    Text(
      verbatim: "Later")
  }
}'
catalog "$good_catalog"
strings_used "Close Tab" "Tab menu item."
run
status=$?
expect "wording marked verbatim fails, naming the file and line" 1 "$status" \
  "src/A.swift:5: Text(verbatim: holds wording" "src/A.swift:12: Text(verbatim:" "src/A.swift:14: Text(verbatim:" \
  "src/A.swift:17: Text(verbatim:" "src/A.swift:18: Text(verbatim:"
if grep -qE "A.swift:(6|7|8|9|10|11|13):" "$work/out"; then
  fail "a value, a sign, a number, an escape and an interpolation pass as verbatim"
else
  pass "a value, a sign, a number, an escape and an interpolation pass as verbatim"
fi

# Scenario: Literal text in an AppKit view.
fixture
source_file A.swift 'import AppKit
let name = String(localized: "Close Tab", bundle: #bundle, comment: "Tab menu item.")
let a = NSTextField(labelWithString: "Downloads")
let b = NSTextField(labelWithString: "")
let c = NSTextField(labelWithString: name)
let d = NSButton(title: "Done", target: nil, action: nil)
let e = NSButton(title: name, target: nil, action: nil)
let f = NSButton(checkboxWithTitle: "Ask before quitting", target: nil, action: nil)
let alert = NSAlert()
alert.messageText = "Clair is up to date"
alert.informativeText = name
alert.addButton(withTitle: "OK")
alert.addButton(withTitle: name)
let field = NSTextField()
field.placeholderString = "Search"
field.stringValue = "0"
field.stringValue = "/"
field.toolTip = "Close This Folder"
let item = NSMenuItem()
item.title = "Copy Link"
item.title = name
let same = item.title == "Copy Link"
item.identifier = NSUserInterfaceItemIdentifier("clair.copyLink")
field.setAccessibilityIdentifier("clair.search")
let attributed = NSAttributedString(string: "Hello")
let dash = NSAttributedString(string: " — ")
let wrapped = NSTextField(
  wrappingLabelWithString: "A longer sentence.")
let window = NSWindow()
window.title = "Settings"
final class SettingsWindow: NSWindow {
  func configure() {
    title = "Preferences"
    toolTip = name
    let label = "Not assigned to a view"
    var title = "A local declaration"
    stringValue = "7"
  }
}
enum Keys: String {
  case title = "title"
  case a = "a", label = "label"
}
func make(title: String = "A default") {}
final class Panel: NSPanel {
  func show(_ kind: Kind) {
    switch kind {
    case .settings: title = "Settings Panel"
    default: title = "Other Panel"
    }
    let count = 0, label = "Internal"
    let first = 1,
      toolTip = "Also a declaration"
    if count > 0 { title = "In a block" }
    private(set) var stringValue = "A property"
  }
}
enum More: String {
  case b = "b",
    paletteLabel = "paletteLabel"
}'
catalog "$good_catalog"
strings_used "Close Tab" "Tab menu item."
run
status=$?
expect "a literal with words in an AppKit label, button or alert fails" 1 "$status" \
  "src/A.swift:3: NSTextField(labelWithString: takes a plain literal with words" "src/A.swift:6: NSButton(title:" \
  "src/A.swift:8: NSButton(checkboxWithTitle:" "src/A.swift:10: .messageText=" "src/A.swift:12: .addButton(withTitle:"
expect "and in an assignment to a field, a tooltip, a title or an attributed string" 1 "$status" \
  "src/A.swift:15: .placeholderString=" "src/A.swift:18: .toolTip=" "src/A.swift:20: .title=" \
  "src/A.swift:25: NSAttributedString(string:" "src/A.swift:27: NSTextField(wrappingLabelWithString:" "src/A.swift:30: .title="
expect "and in an assignment without a receiver, as inside a subclass" 1 "$status" "src/A.swift:33: title="
expect "and in one after a switch case's colon or inside a block" 1 "$status" \
  "src/A.swift:48: title=" "src/A.swift:49: title=" "src/A.swift:54: title="
if grep -qE "A.swift:(34|35|36|37|41|42|44):" "$work/out"; then
  fail "a declaration, an enum case, a default argument and a number pass without a receiver"
else
  pass "a declaration, an enum case, a default argument and a number pass without a receiver"
fi
if grep -qE "A.swift:(51|52|53|55|58|59):" "$work/out"; then
  fail "a later binding, a binding or enum case on a continued line and a property with modifiers pass"
else
  pass "a later binding, a binding or enum case on a continued line and a property with modifiers pass"
fi
if grep -qE "A.swift:(4|5|7|11|13|16|17|21|22|23|24|26):" "$work/out"; then
  fail "a value, an empty literal, a sign, a number, a comparison and an identifier pass in AppKit"
else
  pass "a value, an empty literal, a sign, a number, a comparison and an identifier pass in AppKit"
fi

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
supported fr
run
expect "a string without a French translation passes" 0 $? "translatable"

# translation-sync: "The merge gate rejects languages that don't ship".
# french <language>...: a catalog whose "Close Tab" is translated into each
# language, and whose "Copy Link" is translated into the first.
french() {
  local localizations="" language
  for language in "$@"; do
    [[ -z "$localizations" ]] || localizations+=","
    localizations+="\"$language\" : { \"stringUnit\" : { \"state\" : \"translated\", \"value\" : \"Fermer\" } }"
  done
  catalog "{
    \"Close Tab\" : {
      \"comment\" : \"Tab menu item.\",
      \"localizations\" : { $localizations }
    },
    \"Copy Link\" : {
      \"comment\" : \"Tab menu item.\",
      \"localizations\" : { \"$1\" : { \"stringUnit\" : { \"state\" : \"translated\", \"value\" : \"Copier\" } } }
    }
  }"
  strings_used "Close Tab" "Tab menu item." "Copy Link" "Tab menu item."
}

# Scenario: A shipped language.
fixture
french fr
supported fr
run
expect "a language in \"supported\" passes" 0 $? "translatable"

# Scenario: A stale pull request brings back a removed language.
fixture
french de fr
supported fr
run
expect "a language not in \"supported\" fails, naming it and its strings" 1 $? \
  'language not shipped: de is in the catalog ("Close Tab", "Copy Link")' 'project.xcproj'
if grep -q 'language not shipped: fr' "$work/out"; then
  fail "a supported language beside it isn't named"
else
  pass "a supported language beside it isn't named"
fi

# English, the development language, needs no entry in "supported", as plural
# forms in English show.
fixture
french en
run
expect "the development language passes without being in \"supported\"" 0 $? "translatable"

# A project that can't be read.
fixture
catalog "$good_catalog"
strings_used "Close Tab" "Tab menu item."
printf '{ "localizations": \n' >"$work/project.xcproj"
run
expect "a project that can't be read fails" 1 $? "project.xcproj can't be read"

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
fixture
run --project "$work/none.xcproj"
expect "a missing project exits 2" 2 $? "no project"

if ((failures > 0)); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
