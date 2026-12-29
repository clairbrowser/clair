// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_LIST_SCHEDULE_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_LIST_SCHEDULE_H_

#include <stdint.h>

#include <optional>
#include <string_view>

namespace clair {

// What the updater decides (content-blocking spec, "Lists are kept current"),
// apart from what it fetches. Times are in seconds, from any fixed point.
// Plain C++, so scripts/engine/content-blocking.test.sh can test it without
// Chromium.

inline constexpr int64_t kSecondsPerHour = 60 * 60;
inline constexpr int64_t kSecondsPerDay = 24 * kSecondsPerHour;

inline constexpr int64_t kShortestLifetime = 6 * kSecondsPerHour;
inline constexpr int64_t kLongestLifetime = 14 * kSecondsPerDay;

// How long a copy of a list is good for: its `! Expires:` line, in days or
// hours, no less than 6 hours and no more than 14 days. 4 days when it has no
// such line, or one that can't be read.
int64_t ListLifetime(std::string_view text);

// A list's `! Version:` line, as a number. Nullopt when it has none.
std::optional<int64_t> ListVersion(std::string_view text);

// Whether to use the app's copy of a list over the downloaded one: when the
// app's is newer, by both lists' versions.
bool IsBundledCopyNewer(std::string_view bundled, std::string_view downloaded);

// Whether a server's answer is a filter list, and not an error page.
bool LooksLikeFilterList(std::string_view body);

// The same for a file a list includes. It may start with rules of any kind, or
// hold none, so only a page or an API's answer isn't one.
bool LooksLikeIncludedFile(std::string_view body);

// What is known of a list's checks. A "not modified" answer is a success.
struct ListChecks {
  // Nullopt when Clair has no downloaded copy.
  std::optional<int64_t> last_success;
  // ListLifetime() of that copy.
  int64_t lifetime = 0;
  // The checks that failed since, and when the last of them did.
  int failures = 0;
  int64_t last_failure = 0;
};

// Whether to check a list at `now`. The updater asks once an hour, so a failed
// check is tried again within the hour, and once a day after three in a row.
bool IsCheckDue(const ListChecks& checks, int64_t now);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_LIST_SCHEDULE_H_
