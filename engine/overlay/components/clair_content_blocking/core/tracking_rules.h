// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_TRACKING_RULES_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_TRACKING_RULES_H_

#include <optional>
#include <span>
#include <string>
#include <string_view>
#include <vector>

namespace clair {

// Which parameters of an address only track the user, such as `fbclid`
// (content-blocking spec, "Tracking parameters taken off addresses"). Plain
// C++, so scripts/engine/content-blocking.test.sh can test it without Chromium.

// A rule of Brave's list, native/ContentBlocking/query-filter.json: the
// parameters it takes off the addresses that one of `include` matches and none
// of `exclude` does. Its patterns are `<scheme>://<host>/<path>`, where a
// scheme or a host may be `*`, a host may start with `*.` for its subdomains
// and itself, and a path may have `*` anywhere.
struct TrackingRule {
  std::vector<std::string> include;
  std::vector<std::string> exclude;
  std::vector<std::string> parameters;
};

// An `http` or `https` address in parts, as GURL has them: in lower case but
// for the path and the query.
struct AddressParts {
  std::string_view spec;
  std::string_view scheme;
  std::string_view host;
  // With its first slash.
  std::string_view path;
  // Without the question mark.
  std::string_view query;
};

// The query without its tracking parameters: those of `rules`, and a few that
// Brave has in its code, which some addresses need. The others stay as they
// are, in their order. Nullopt when it has none.
std::optional<std::string> WithoutTracking(const AddressParts& address,
                                           std::span<const TrackingRule> rules);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_TRACKING_RULES_H_
