// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/core/list_schedule.h"

#include <stddef.h>

#include <algorithm>
#include <charconv>
#include <string>
#include <string_view>

namespace clair {

namespace {

constexpr int64_t kDefaultLifetime = 4 * kSecondsPerDay;

constexpr int kFailuresBeforeBackingOff = 3;

// How much of a list its header is looked for in.
constexpr size_t kHeaderSize = 4096;

std::string_view SkipSpace(std::string_view text) {
  text.remove_prefix(std::min(text.find_first_not_of(" \t"), text.size()));
  return text;
}

// The value of the comment "! <name>: <value>" near the start of `text`. Empty
// when there is none.
std::string_view HeaderValue(std::string_view text, std::string_view name) {
  text = text.substr(0, kHeaderSize);
  while (!text.empty()) {
    const size_t end = text.find('\n');
    std::string_view line = text.substr(0, end);
    text.remove_prefix(end == std::string_view::npos ? text.size() : end + 1);
    if (!line.starts_with('!') && !line.starts_with('#')) {
      continue;
    }
    line = SkipSpace(line.substr(1));
    if (!line.starts_with(name)) {
      continue;
    }
    line = SkipSpace(line.substr(name.size()));
    if (line.starts_with(':')) {
      return SkipSpace(line.substr(1));
    }
  }
  return {};
}

// Takes the number `text` starts with off it.
std::optional<int64_t> TakeNumber(std::string_view& text) {
  int64_t number = 0;
  const auto [end, error] =
      std::from_chars(text.data(), text.data() + text.size(), number);
  if (error != std::errc() || number < 0) {
    return std::nullopt;
  }
  text.remove_prefix(end - text.data());
  return number;
}

bool IsLetter(char c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

// `text` without the byte order mark it may start with.
std::string_view WithoutMark(std::string_view text) {
  if (text.starts_with("\xEF\xBB\xBF")) {
    text.remove_prefix(3);
  }
  return text;
}

}  // namespace

int64_t ListLifetime(std::string_view text) {
  std::string_view value = HeaderValue(text, "Expires");
  const std::optional<int64_t> count = TakeNumber(value);
  if (!count) {
    return kDefaultLifetime;
  }
  // "4 days", "12 hours (update frequency)" or "5d". uBlock Origin takes a
  // number alone as days.
  value = SkipSpace(value);
  std::string unit;
  while (unit.size() < value.size() && IsLetter(value[unit.size()])) {
    unit += static_cast<char>(value[unit.size()] | 0x20);
  }
  const bool hours = unit == "h" || unit == "hour" || unit == "hours";
  if (!hours && !unit.empty() && unit != "d" && unit != "day" &&
      unit != "days") {
    return kDefaultLifetime;
  }
  // Clamped first, so that a huge number can't overflow.
  return std::clamp(
      std::min<int64_t>(*count, 1000) * (hours ? kSecondsPerHour
                                               : kSecondsPerDay),
      kShortestLifetime, kLongestLifetime);
}

std::optional<int64_t> ListVersion(std::string_view text) {
  std::string_view value = HeaderValue(text, "Version");
  return TakeNumber(value);
}

bool IsBundledCopyNewer(std::string_view bundled, std::string_view downloaded) {
  const std::optional<int64_t> bundled_version = ListVersion(bundled);
  const std::optional<int64_t> downloaded_version = ListVersion(downloaded);
  return bundled_version && downloaded_version &&
         *bundled_version > *downloaded_version;
}

bool LooksLikeIncludedFile(std::string_view body) {
  body = WithoutMark(body);
  body.remove_prefix(std::min(body.find_first_not_of(" \t\r\n"), body.size()));
  return !body.starts_with('<') && !body.starts_with('{');
}

bool LooksLikeFilterList(std::string_view body) {
  if (!LooksLikeIncludedFile(body)) {
    return false;
  }
  body = WithoutMark(body);
  constexpr int kLinesToRead = 20;
  int lines = 0;
  while (!body.empty() && lines < kLinesToRead) {
    const size_t end = body.find('\n');
    const std::string_view line = SkipSpace(body.substr(0, end));
    body.remove_prefix(end == std::string_view::npos ? body.size() : end + 1);
    if (line.empty() || line == "\r") {
      continue;
    }
    ++lines;
    if (line.starts_with('!') || line.starts_with("||") ||
        line.starts_with("@@") || line.contains("##") ||
        line.contains("#@#") ||
        (line.starts_with('[') && line.contains("lock"))) {
      return true;
    }
  }
  return false;
}

bool IsCheckDue(const ListChecks& checks, int64_t now) {
  if (checks.failures >= kFailuresBeforeBackingOff) {
    // A clock set back since doesn't put the next check off for longer.
    return now < checks.last_failure ||
           now - checks.last_failure >= kSecondsPerDay;
  }
  if (checks.failures > 0 || !checks.last_success) {
    return true;
  }
  return now < *checks.last_success ||
         now - *checks.last_success >= checks.lifetime;
}

}  // namespace clair
