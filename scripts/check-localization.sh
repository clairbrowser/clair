#!/bin/bash
# Checks that the native layer's text stays translatable (build-pipeline spec,
# "Merge gate keeps the native layer's text translatable";
# add-localization-support design D12). Run it after building ClairUI:
#
#   check-localization.sh --derived-data <dir> [--source <dir>] [--catalog <file>] [--project <file>] [--write]
#
# 1. Bundle: every String(localized:, AttributedString(localized:,
#    LocalizedStringResource( and Text(" in the source names
#    `bundle: #bundle` among its arguments, so it reads ClairUI's catalog and
#    not Chromium's app bundle.
# 2. Literals: no control, modifier or menu that shows its text takes a plain,
#    non-empty literal (Button(", .help(", NSMenuItem(title: "…; see
#    literal_patterns below). An empty literal passes.
#    Wording: Text(verbatim:) is for text that isn't Clair's, and AppKit's
#    own forms (NSTextField(labelWithString:, NSButton(title:,
#    addButton(withTitle:, an assignment to title, stringValue, toolTip…,
#    with or without a receiver; see appkit_patterns below) take text of any
#    kind. In both, a literal fails
#    when its own characters include a letter, so a value, a sign such as "/"
#    and a number pass (close-localization-gaps design D4).
# 3. Sync: the catalog lists exactly the strings the source looks up. A copy
#    is synced with the build's .stringsdata (xcstringstool sync) and compared
#    entry by entry with the committed catalog.
# 4. Comments: every entry in the catalog has a comment for translators.
# 5. Languages: every language in the catalog is the project's development
#    language or one of its "supported" languages, since Xcode compiles every
#    language the catalog holds (sync-translations-with-crowdin design D8).
#
# A missing translation fails none of them. Checks 1 and 2 name the file and
# line; checks 3 and 4 name the string; check 5 names the language and the
# strings that hold it. Exits 0 when every check passes, 1
# when one fails, 2 on bad input.
#
# --derived-data is the build's derived data folder, which holds ClairUI's
# .stringsdata under .../ClairUI.build/Objects-normal/<arch>/. Use a fresh
# one, or one only this checkout builds into: a source file deleted since its
# last build leaves its .stringsdata behind. --source defaults to
# native/ClairUI, --catalog to its Localizable.xcstrings and --project to
# native/ClairUI.xcodeproj/project.xcproj. --write syncs the
# catalog itself first, as an Xcode build in the IDE does, so check 3 then
# fails only on stale strings.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
source_dir="$root/native/ClairUI"
catalog=""
project="$root/native/ClairUI.xcodeproj/project.xcproj"
derived_data=""
write=""

die() {
  echo "check-localization: $1" >&2
  exit 2
}

while (($# > 0)); do
  case "$1" in
    --derived-data) derived_data="${2-}"; shift 2 || die "--derived-data needs a folder" ;;
    --source) source_dir="${2-}"; shift 2 || die "--source needs a folder" ;;
    --catalog) catalog="${2-}"; shift 2 || die "--catalog needs a file" ;;
    --project) project="${2-}"; shift 2 || die "--project needs a file" ;;
    --write) write=1; shift ;;
    -h | --help) sed -n '/^#   check-localization.sh/p' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2 ;;
    *) die "unknown argument '$1'" ;;
  esac
done

[[ -d "$source_dir" ]] || die "no source folder '$source_dir'"
[[ -n "$catalog" ]] || catalog="$source_dir/Localizable.xcstrings"
[[ -f "$catalog" ]] || die "no catalog '$catalog'"
[[ -f "$project" ]] || die "no project '$project'"
[[ -n "$derived_data" ]] || die "--derived-data is required: the build's derived data folder"
[[ -d "$derived_data" ]] || die "no derived data folder '$derived_data'"
command -v python3 >/dev/null || die "python3 is needed to read the catalog"

stringsdata=()
while IFS= read -r file; do
  stringsdata+=("$file")
done < <(find "$derived_data" -path '*/ClairUI.build/Objects-normal/*' -name '*.stringsdata' | LC_ALL=C sort)
((${#stringsdata[@]} > 0)) || die "no ClairUI .stringsdata under '$derived_data'; build ClairUI first"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# xcstringstool reads the table's name from the file's.
cp "$catalog" "$work/Localizable.xcstrings"
xcrun xcstringstool sync "$work/Localizable.xcstrings" --stringsdata "${stringsdata[@]}" >"$work/sync.log" 2>&1 \
  || { cat "$work/sync.log" >&2; die "xcstringstool sync failed"; }
if [[ -n "$write" ]]; then
  cp "$work/Localizable.xcstrings" "$catalog"
fi

# The scanner masks comments and string contents, so a pattern never matches
# inside them, and keeps each string's quotes and interpolations, so a call's
# arguments can be found by balancing parentheses.
python3 -I - "$root" "$source_dir" "$catalog" "$work/Localizable.xcstrings" "$project" <<'PY'
import json
import os
import re
import sys

root, source_dir, catalog_path, synced_path, project_path = sys.argv[1:6]
failures = 0


def fail(message):
    global failures
    failures += 1
    print(message)


def mask(src):
    """Returns src with comments blanked and string contents replaced by x,
    keeping newlines, quotes and interpolated code, so offsets still match."""
    out = list(src)
    n = len(src)
    i = 0
    # Each entry: ("code", depth) for code (depth -1 at the top level), or
    # ("str", multiline, hashes).
    stack = [("code", -1)]

    def blank(a, b, ch=" "):
        for k in range(a, b):
            if out[k] != "\n":
                out[k] = ch

    while i < n:
        top = stack[-1]
        c = src[i]
        if top[0] == "code":
            if src.startswith("//", i):
                end = src.find("\n", i)
                end = n if end < 0 else end
                blank(i, end)
                i = end
                continue
            if src.startswith("/*", i):
                depth, j = 1, i + 2
                while j < n and depth:
                    if src.startswith("/*", j):
                        depth, j = depth + 1, j + 2
                    elif src.startswith("*/", j):
                        depth, j = depth - 1, j + 2
                    else:
                        j += 1
                blank(i, j)
                i = j
                continue
            m = re.compile(r'(#*)("""|")').match(src, i)
            if m and (m.group(1) == "" or c == "#"):
                stack.append(("str", m.group(2) == '"""', len(m.group(1))))
                i = m.end()
                continue
            if c == "(":
                if top[1] >= 0:
                    stack[-1] = ("code", top[1] + 1)
            elif c == ")":
                if top[1] == 0:
                    stack.pop()
                elif top[1] > 0:
                    stack[-1] = ("code", top[1] - 1)
            i += 1
            continue
        _, multiline, hashes = top
        close = ('"""' if multiline else '"') + "#" * hashes
        escape = "\\" + "#" * hashes
        if src.startswith(close, i):
            stack.pop()
            i += len(close)
            continue
        if src.startswith(escape, i):
            j = i + len(escape)
            if j < n and src[j] == "(":
                blank(i, j)
                stack.append(("code", 0))
                i = j + 1
                continue
            blank(i, min(j + 1, n), "x")
            i = j + 1
            continue
        blank(i, i + 1, "x")
        i += 1
    return "".join(out)


def closing(masked, open_index):
    depth = 0
    for k in range(open_index, len(masked)):
        if masked[k] == "(":
            depth += 1
        elif masked[k] == ")":
            depth -= 1
            if depth == 0:
                return k
    return len(masked)


def top_level(text):
    out, depth = [], 0
    for ch in text:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        elif depth == 0:
            out.append(ch)
    return "".join(out)


lookup_pattern = re.compile(
    r'(?<![\w.])(?:(?:String|AttributedString)\(\s*localized:|LocalizedStringResource\(|Text\(\s*(?:#*)")')
bundle_pattern = re.compile(r"\bbundle:\s*#bundle\b")
# Controls, modifiers and menus that show the text they're given. Text( is
# check 1's: a Text literal is a lookup, which must name the bundle.
literal_patterns = re.compile(
    r'(?:(?<![\w.])(?:Button|Label|Toggle|TextField|SecureField|Picker|Section|Menu|Link|LabeledContent)\(\s*'
    r'|\.(?:help|accessibilityLabel|accessibilityHint|accessibilityValue|navigationTitle|tooltip'
    r'|setAccessibilityLabel|setAccessibilityHelp)\(\s*'
    r'|(?<![\w.])(?:NSMenuItem|NSMenu)\(\s*title:\s*)'
    r'(#*)("""|")')


# Text(verbatim:) with a literal argument. With a value it isn't matched.
verbatim_pattern = re.compile(r'(?<![\w.])Text\(\s*verbatim:\s*(#*)("""|")')
# AppKit's forms that show the text they're given, which also take signs,
# numbers and values that aren't Clair's wording.
appkit_patterns = re.compile(
    r'(?:(?<![\w.])NSTextField\(\s*(?:labelWithString|wrappingLabelWithString|string):\s*'
    r'|(?<![\w.])NSButton\(\s*(?:title|checkboxWithTitle|radioButtonWithTitle):\s*'
    r'|(?<![\w.])NSAttributedString\(\s*string:\s*'
    r'|\.addButton\(\s*withTitle:\s*'
    r'|\.(?:title|stringValue|toolTip|messageText|informativeText|placeholderString|label|paletteLabel)'
    r'\s*=\s*)'
    r'(#*)("""|")')
# The same properties assigned without a receiver, as inside a subclass of the
# view or window (`title = "Settings"`). A declaration (`let title = "…"`) and
# an enum case's raw value aren't assignments to a view.
appkit_bare_assignment = re.compile(
    r'(?<![\w.])(?:title|stringValue|toolTip|messageText|informativeText|placeholderString|label|paletteLabel)'
    r'\s*=\s*(#*)("""|")')
declaration_start = re.compile(
    r'^\s*(?:@\w+\s+)*'
    r'(?:(?:private|fileprivate|internal|public|open|static|class|final|lazy|weak|unowned|nonisolated|override)\s+)*'
    r'(?:let|var)\b')
enum_case_start = re.compile(r'^\s*(?:indirect\s+)?case\b')


def in_declaration(masked, start):
    """Whether the `name = "…"` at `start` is a binding of a let or var, or an
    enum case's raw value, and not an assignment. The statement is read from
    its start: the lines before that end in a comma belong to it, and it
    begins after the last `;`, `{` or `}`. A switch's `case …:` has a colon
    before the assignment, which an enum case's list doesn't."""
    line_start = masked.rfind("\n", 0, start) + 1
    statement = masked[line_start:start]
    while line_start > 0:
        previous_start = masked.rfind("\n", 0, line_start - 1) + 1
        previous = masked[previous_start:line_start - 1]
        if not previous.rstrip().endswith(","):
            break
        statement = previous + "\n" + statement
        line_start = previous_start
    statement = statement[max(statement.rfind(";"), statement.rfind("{"), statement.rfind("}")) + 1:]
    statement = top_level(statement)
    if declaration_start.match(statement):
        return True
    return bool(enum_case_start.match(statement)) and ":" not in statement


def literal_has_letter(src, masked, hashes, delimiter, start):
    """Whether the literal whose contents begin at `start` has a letter among
    its own characters: not inside an interpolation, and not part of an escape
    such as \\n or \\u{2026}."""
    close = delimiter + "#" * hashes
    escape = "\\" + "#" * hashes
    n = len(src)
    depth = 0
    k = start
    while k < n:
        if depth:
            # Interpolated code: the mask keeps its parentheses and blanks the
            # ones inside nested strings.
            if masked[k] == "(":
                depth += 1
            elif masked[k] == ")":
                depth -= 1
            k += 1
        elif src.startswith(close, k):
            return False
        elif src.startswith(escape, k):
            j = k + len(escape)
            if j < n and src[j] == "(":
                depth, k = 1, j + 1
            elif src.startswith("u{", j):
                end = src.find("}", j)
                k = n if end < 0 else end + 1
            else:
                k = j + 1
        elif src[k].isalpha():
            return True
        else:
            k += 1
    return False


def literal_is_empty(src, hashes, delimiter, start):
    """Whether the literal whose contents begin at `start` holds nothing: a
    single-line one closes at once, and a multiline one has only blank lines
    before its closing delimiter."""
    close = delimiter + "#" * hashes
    if delimiter == '"':
        return src.startswith(close, start)
    end = src.find(close, start)
    return end >= 0 and not src[start:end].strip()

sources = []
for directory, _, files in os.walk(source_dir):
    for name in files:
        if name.endswith(".swift"):
            sources.append(os.path.join(directory, name))

for path in sorted(sources):
    shown = os.path.relpath(path, root) if path.startswith(root + os.sep) else path
    with open(path, encoding="utf-8") as handle:
        src = handle.read()
    masked = mask(src)
    for match in lookup_pattern.finditer(masked):
        open_index = masked.index("(", match.start())
        arguments = top_level(masked[open_index + 1:closing(masked, open_index)])
        if not bundle_pattern.search(arguments):
            line = masked.count("\n", 0, match.start()) + 1
            call = re.sub(r"\s+", "", match.group(0)).rstrip('"#')
            fail(f"{shown}:{line}: {call} doesn't name `bundle: #bundle`, so it would read Chromium's bundle")
    for match in literal_patterns.finditer(masked):
        if literal_is_empty(src, len(match.group(1)), match.group(2), match.end()):
            continue
        line = masked.count("\n", 0, match.start()) + 1
        call = re.sub(r"\s+", "", masked[match.start():match.end()]).rstrip('"#')
        fail(f"{shown}:{line}: {call} takes a plain literal; pass Text(\"…\", bundle: #bundle, comment: …) "
             "or a looked-up String")
    for match in verbatim_pattern.finditer(masked):
        if literal_has_letter(src, masked, len(match.group(1)), match.group(2), match.end()):
            line = masked.count("\n", 0, match.start()) + 1
            fail(f"{shown}:{line}: Text(verbatim: holds wording, and verbatim is for text that isn't Clair's; "
                 "look it up with Text(\"…\", bundle: #bundle, comment: …)")
    for match in appkit_patterns.finditer(masked):
        if literal_has_letter(src, masked, len(match.group(1)), match.group(2), match.end()):
            line = masked.count("\n", 0, match.start()) + 1
            call = re.sub(r"\s+", "", masked[match.start():match.end()]).rstrip('"#')
            fail(f"{shown}:{line}: {call} takes a plain literal with words in it; pass a looked-up String")
    for match in appkit_bare_assignment.finditer(masked):
        if in_declaration(masked, match.start()):
            continue
        if literal_has_letter(src, masked, len(match.group(1)), match.group(2), match.end()):
            line = masked.count("\n", 0, match.start()) + 1
            call = re.sub(r"\s+", "", masked[match.start():match.end()]).rstrip('"#')
            fail(f"{shown}:{line}: {call} takes a plain literal with words in it; pass a looked-up String")

with open(catalog_path, encoding="utf-8") as handle:
    committed = json.load(handle).get("strings", {})
with open(synced_path, encoding="utf-8") as handle:
    synced = json.load(handle).get("strings", {})

for key in sorted(set(synced) - set(committed)):
    fail(f"not in the catalog: {json.dumps(key, ensure_ascii=False)} is in the source; "
         "build ClairUI and sync the catalog")
for key in sorted(set(committed) - set(synced)):
    fail(f"not in the source: {json.dumps(key, ensure_ascii=False)} is in the catalog only; "
         "build ClairUI and sync the catalog")
for key in sorted(set(committed) & set(synced)):
    if synced[key].get("extractionState") == "stale":
        fail(f"not in the source: {json.dumps(key, ensure_ascii=False)} is stale in the catalog; "
             "remove it, or keep it in the source")
    elif synced[key] != committed[key]:
        fail(f"out of date: {json.dumps(key, ensure_ascii=False)} differs from the source "
             "(its comment, most likely); build ClairUI and sync the catalog")
for key in sorted(committed):
    if not str(committed[key].get("comment", "")).strip():
        fail(f"no comment: {json.dumps(key, ensure_ascii=False)} has no comment for translators")


def without_trailing_commas(text):
    """Returns text with each comma that only precedes a closing bracket or
    brace dropped, outside strings, since project.xcproj allows them and
    json doesn't."""
    out = []
    in_string = False
    escaped = False
    for i, ch in enumerate(text):
        if in_string:
            out.append(ch)
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_string = False
            continue
        if ch == '"':
            in_string = True
        elif ch == ",":
            rest = text[i + 1:].lstrip()
            if rest[:1] in ("]", "}"):
                continue
        out.append(ch)
    return "".join(out)


with open(project_path, encoding="utf-8") as handle:
    try:
        project = json.loads(without_trailing_commas(handle.read()))
    except ValueError as error:
        fail(f"project: {os.path.relpath(project_path, root)} can't be read: {error}")
        project = {}
localizations = project.get("localizations", {})
allowed = {localizations.get("development", "en")} | set(localizations.get("supported", []))
holders = {}
for key in sorted(committed):
    for language in committed[key].get("localizations", {}):
        if language not in allowed:
            holders.setdefault(language, []).append(key)
for language in sorted(holders):
    keys = holders[language]
    shown = ", ".join(json.dumps(key, ensure_ascii=False) for key in keys[:3])
    more = f" and {len(keys) - 3} more" if len(keys) > 3 else ""
    fail(f"language not shipped: {language} is in the catalog ({shown}{more}) but not in \"supported\" "
         f"in {os.path.relpath(project_path, root)}; add it there to ship it, or remove its entries")

if failures:
    print(f"check-localization: {failures} problem(s); see docs/native-window.md, \"Localization\"")
    sys.exit(1)
print("check-localization: the native layer's text is translatable")
PY
