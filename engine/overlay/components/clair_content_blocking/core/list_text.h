// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_LIST_TEXT_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_LIST_TEXT_H_

#include <stddef.h>

#include <functional>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace clair {

// What the lists' texts mean to a blocker, and adblock-rust leaves to its
// caller: their directives, `!#if` and `!#include`. Plain C++, so
// scripts/engine/content-blocking.test.sh can test it without Chromium.

// A file's text once its conditions are resolved.
struct PreprocessedText {
  // The lines that apply to Clair.
  std::string text;
  // The files the lines that apply include, as written.
  std::vector<std::string> includes;
};

// Drops the blocks of `text` whose `!#if` condition fails. Clair counts as
// uBlock Origin in a Chromium browser with user stylesheets; every other name
// is false, those it doesn't know included, and so is a condition that can't
// be read. A block that is never closed ends with the text.
PreprocessedText PreprocessList(std::string_view text);

// The name of a file `file` includes as `include`, relative to the list's own
// folder as `file` is. Nullopt when it isn't a plain relative path that stays
// in that folder.
std::optional<std::string> ResolveInclude(std::string_view file,
                                          std::string_view include);

// How many files one list may be made of, and how deep they may include each
// other.
inline constexpr size_t kMaxListFiles = 50;
inline constexpr int kMaxIncludeDepth = 5;

// A list made whole from its files.
struct AssembledList {
  // Every file's lines that apply, one file after another.
  std::string text;
  // The included files used, each once, in order. An include that leaves the
  // list's folder, or goes past the limits, is left out.
  std::vector<std::string> files;
  // Those `read` had no text for. The list is whole when there are none.
  std::vector<std::string> missing;
};

// Makes a list from the text of its own file and `read`, which gives an
// included file's text by its name, or null. The text must live until this
// returns.
AssembledList AssembleList(
    std::string_view main_text,
    const std::function<const std::string*(const std::string& name)>& read);

// The lines of `text` whose rule names `popup` or `all` among its options, and
// their exceptions: all the engine for pop-ups needs.
std::string PopupLines(std::string_view text);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_LIST_TEXT_H_
