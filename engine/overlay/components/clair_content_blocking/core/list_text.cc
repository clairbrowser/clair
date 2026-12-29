// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/core/list_text.h"

#include <algorithm>
#include <utility>

namespace clair {

namespace {

constexpr std::string_view kSpace = " \t\r\n\f\v";

std::string_view Trim(std::string_view text) {
  const size_t start = text.find_first_not_of(kSpace);
  if (start == std::string_view::npos) {
    return {};
  }
  return text.substr(start, text.find_last_not_of(kSpace) - start + 1);
}

// Takes the next line off `text`, without its end. False once there is none.
bool NextLine(std::string_view& text, std::string_view& line) {
  if (text.empty()) {
    return false;
  }
  const size_t end = text.find('\n');
  line = text.substr(0, end);
  text.remove_prefix(end == std::string_view::npos ? text.size() : end + 1);
  if (line.ends_with('\r')) {
    line.remove_suffix(1);
  }
  return true;
}

// Whether `line` is the directive `name`, with its argument in `argument`.
bool IsDirective(std::string_view line,
                 std::string_view name,
                 std::string_view& argument) {
  if (!line.starts_with(name)) {
    return false;
  }
  line.remove_prefix(name.size());
  // Not "!#iffy".
  if (!line.empty() && !kSpace.contains(line.front()) && line.front() != '(' &&
      line.front() != '!') {
    return false;
  }
  argument = Trim(line);
  return true;
}

bool IsTrueName(std::string_view name) {
  return name == "ext_ublock" || name == "env_chromium" ||
         name == "cap_user_stylesheet" || name == "true";
}

bool IsNameCharacter(char c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
         (c >= '0' && c <= '9') || c == '_' || c == '.' || c == '-';
}

// Reads a condition: names with `!`, `&&`, `||` and parentheses, where `&&`
// binds tighter than `||`.
class Condition {
 public:
  static bool Holds(std::string_view text) {
    Condition condition(text);
    const bool holds = condition.Or();
    condition.SkipSpace();
    return condition.valid_ && condition.rest_.empty() && holds;
  }

 private:
  // Deeper than any list goes, so that a hostile one can't use up the stack.
  static constexpr int kMaxDepth = 32;

  explicit Condition(std::string_view text) : rest_(text) {}

  void SkipSpace() {
    rest_.remove_prefix(
        std::min(rest_.find_first_not_of(kSpace), rest_.size()));
  }

  bool Take(std::string_view token) {
    SkipSpace();
    if (!rest_.starts_with(token)) {
      return false;
    }
    rest_.remove_prefix(token.size());
    return true;
  }

  bool Or() {
    bool holds = And();
    while (valid_ && Take("||")) {
      const bool next = And();
      holds = holds || next;
    }
    return holds;
  }

  bool And() {
    bool holds = Not();
    while (valid_ && Take("&&")) {
      const bool next = Not();
      holds = holds && next;
    }
    return holds;
  }

  bool Not() {
    bool negated = false;
    while (Take("!")) {
      negated = !negated;
    }
    return Term() != negated;
  }

  bool Term() {
    if (Take("(")) {
      if (++depth_ > kMaxDepth) {
        valid_ = false;
        return false;
      }
      const bool holds = Or();
      --depth_;
      valid_ = valid_ && Take(")");
      return holds;
    }
    SkipSpace();
    size_t length = 0;
    while (length < rest_.size() && IsNameCharacter(rest_[length])) {
      ++length;
    }
    if (length == 0) {
      valid_ = false;
      return false;
    }
    const bool holds = IsTrueName(rest_.substr(0, length));
    rest_.remove_prefix(length);
    return holds;
  }

  std::string_view rest_;
  bool valid_ = true;
  int depth_ = 0;
};

// Whether `options`, what follows a rule's last `$`, reads as a list of
// options that has `popup` or `all`.
bool NamesPopups(std::string_view options) {
  while (!options.empty()) {
    const size_t comma = options.find(',');
    const std::string_view option = Trim(options.substr(0, comma));
    if (option == "popup" || option == "all") {
      return true;
    }
    options.remove_prefix(comma == std::string_view::npos ? options.size()
                                                          : comma + 1);
  }
  return false;
}

// Assembles a list's files, depth first, so an included file's lines come
// after those of the file that includes it.
class Assembler {
 public:
  explicit Assembler(
      const std::function<const std::string*(const std::string&)>& read)
      : read_(read) {}

  void Add(std::string_view text, const std::string& file, int depth) {
    PreprocessedText preprocessed = PreprocessList(text);
    list_.text += preprocessed.text;
    if (depth == kMaxIncludeDepth) {
      return;
    }
    for (const std::string& include : preprocessed.includes) {
      std::optional<std::string> name = ResolveInclude(file, include);
      // Once each, which also ends a circle. The list's own file counts.
      if (!name || std::ranges::contains(list_.files, *name) ||
          list_.files.size() + 1 >= kMaxListFiles) {
        continue;
      }
      list_.files.push_back(*name);
      if (const std::string* included = read_(*name)) {
        Add(*included, *name, depth + 1);
      } else {
        list_.missing.push_back(*std::move(name));
      }
    }
  }

  AssembledList Take() { return std::move(list_); }

 private:
  const std::function<const std::string*(const std::string&)>& read_;
  AssembledList list_;
};

}  // namespace

PreprocessedText PreprocessList(std::string_view text) {
  PreprocessedText result;
  result.text.reserve(text.size());
  // For each open block, whether the branch being read applies by itself, and
  // whether the condition held.
  struct Block {
    bool applies;
    bool held;
  };
  std::vector<Block> blocks;
  // How many of them don't apply. A line counts when none does.
  size_t inactive = 0;
  std::string_view line;
  while (NextLine(text, line)) {
    std::string_view argument;
    if (line.starts_with("!#")) {
      if (IsDirective(line, "!#if", argument)) {
        const bool holds = Condition::Holds(argument);
        blocks.push_back({.applies = holds, .held = holds});
        inactive += !holds;
        continue;
      }
      if (IsDirective(line, "!#else", argument)) {
        if (!blocks.empty()) {
          Block& block = blocks.back();
          inactive -= !block.applies;
          block.applies = !block.held;
          inactive += !block.applies;
        }
        continue;
      }
      if (IsDirective(line, "!#endif", argument)) {
        if (!blocks.empty()) {
          inactive -= !blocks.back().applies;
          blocks.pop_back();
        }
        continue;
      }
    }
    if (inactive > 0) {
      continue;
    }
    if (IsDirective(line, "!#include", argument)) {
      // The path ends at the first space, as in uBlock Origin.
      argument = argument.substr(0, argument.find_first_of(kSpace));
      if (!argument.empty()) {
        result.includes.emplace_back(argument);
      }
      continue;
    }
    result.text += line;
    result.text += '\n';
  }
  return result;
}

std::optional<std::string> ResolveInclude(std::string_view file,
                                          std::string_view include) {
  // Only what a file's name in a folder needs. No ':' or leading '/', which
  // would name another place, and no '%' but a space's "%20", since others
  // could spell "..".
  if (include.empty() || include.starts_with('/') || include.ends_with('/')) {
    return std::nullopt;
  }
  for (size_t i = 0; i < include.size(); ++i) {
    const char c = include[i];
    if (!IsNameCharacter(c) && c != '/' && c != '+' && c != '@' && c != '~' &&
        !include.substr(i).starts_with("%20")) {
      return std::nullopt;
    }
  }
  for (std::string_view rest = include; !rest.empty();) {
    const size_t slash = rest.find('/');
    const std::string_view part = rest.substr(0, slash);
    if (part.empty() || part == "." || part == "..") {
      return std::nullopt;
    }
    rest.remove_prefix(slash == std::string_view::npos ? rest.size()
                                                       : slash + 1);
  }
  const size_t folder = file.rfind('/');
  std::string name;
  if (folder != std::string_view::npos) {
    name = file.substr(0, folder + 1);
  }
  name += include;
  return name;
}

AssembledList AssembleList(
    std::string_view main_text,
    const std::function<const std::string*(const std::string& name)>& read) {
  Assembler assembler(read);
  assembler.Add(main_text, std::string(), 0);
  return assembler.Take();
}

std::string PopupLines(std::string_view text) {
  std::string lines;
  std::string_view line;
  while (NextLine(text, line)) {
    // Fewer lines than one in fifty has a `$` and either word.
    const size_t dollar = line.rfind('$');
    if (dollar == std::string_view::npos || line.starts_with('!') ||
        !NamesPopups(line.substr(dollar + 1))) {
      continue;
    }
    lines += line;
    lines += '\n';
  }
  return lines;
}

}  // namespace clair
