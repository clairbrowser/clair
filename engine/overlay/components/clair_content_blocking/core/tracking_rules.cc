// Copyright (c) 2023-2026 The Brave Authors. All rights reserved.
// Copyright 2026 The Clair Authors
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

// Adapted from Brave's components/query_filter/browser/utils.cc. Its patterns
// are looked for anywhere in an address, so one for x.com also matches another
// site's address with an x.com one in its query. Here a host is only a host.

#include "components/clair_content_blocking/core/tracking_rules.h"

#include <algorithm>
#include <array>
#include <cstddef>

namespace clair {

namespace {

// Parameters that some addresses need, by a text such an address has.
struct ConditionalParameter {
  std::string_view name;
  std::array<std::string_view, 3> needed_with;
};

constexpr ConditionalParameter kConditionalParameters[] = {
    // https://github.com/brave/brave-browser/issues/44341
    {"ck_subscriber_id", {"/unsubscribe"}},
    // https://github.com/brave/brave-browser/issues/30731
    {"h_sid", {"/email/"}},
    {"h_slt", {"/email/"}},
    // https://github.com/brave/brave-browser/issues/9018
    {"mkt_tok", {"unsubscribe", "Unsubscribe", "emailWebview"}},
};

// It has another address inside its own, which it checks for changes.
// https://github.com/brave/brave-browser/issues/41134
constexpr std::string_view kUntouchedHost = "urldefense.com";

// Whether `text` is `pattern`, whose `*` stands for anything.
bool MatchesGlob(std::string_view text, std::string_view pattern) {
  size_t t = 0;
  size_t p = 0;
  // Where to go on from when what follows the last `*` doesn't match.
  size_t star = std::string_view::npos;
  size_t resume = 0;
  while (t < text.size()) {
    if (p < pattern.size() && pattern[p] == '*') {
      star = p++;
      resume = t;
    } else if (p < pattern.size() && pattern[p] == text[t]) {
      ++p;
      ++t;
    } else if (star != std::string_view::npos) {
      p = star + 1;
      t = ++resume;
    } else {
      return false;
    }
  }
  return pattern.find_first_not_of('*', p) == std::string_view::npos;
}

bool MatchesHost(std::string_view host, std::string_view pattern) {
  if (pattern == "*") {
    return true;
  }
  if (!pattern.starts_with("*.")) {
    return host == pattern;
  }
  const std::string_view domain = pattern.substr(2);
  return host == domain || (host.size() > domain.size() &&
                            host.ends_with(domain) &&
                            host[host.size() - domain.size() - 1] == '.');
}

// One that can't be read matches nothing.
bool Matches(const AddressParts& address, std::string_view pattern) {
  const size_t scheme_end = pattern.find("://");
  if (scheme_end == std::string_view::npos) {
    return false;
  }
  const std::string_view scheme = pattern.substr(0, scheme_end);
  pattern.remove_prefix(scheme_end + 3);
  const size_t host_end = pattern.find('/');
  if (host_end == std::string_view::npos ||
      (scheme != "*" && scheme != address.scheme) ||
      !MatchesHost(address.host, pattern.substr(0, host_end))) {
    return false;
  }
  std::string path(address.path);
  if (!address.query.empty()) {
    path.append("?").append(address.query);
  }
  return MatchesGlob(path, pattern.substr(host_end));
}

bool MatchesAny(const AddressParts& address,
                const std::vector<std::string>& patterns) {
  return std::ranges::any_of(patterns, [&](const std::string& pattern) {
    return Matches(address, pattern);
  });
}

bool IsNeeded(const ConditionalParameter& parameter, std::string_view spec) {
  return std::ranges::any_of(parameter.needed_with, [&](std::string_view text) {
    return !text.empty() && spec.contains(text);
  });
}

}  // namespace

std::optional<std::string> WithoutTracking(
    const AddressParts& address,
    std::span<const TrackingRule> rules) {
  if (address.query.empty() || address.host == kUntouchedHost) {
    return std::nullopt;
  }

  std::vector<std::string_view> tracking;
  for (const TrackingRule& rule : rules) {
    if (MatchesAny(address, rule.include) &&
        !MatchesAny(address, rule.exclude)) {
      tracking.insert(tracking.end(), rule.parameters.begin(),
                      rule.parameters.end());
    }
  }
  for (const ConditionalParameter& parameter : kConditionalParameters) {
    if (!IsNeeded(parameter, address.spec)) {
      tracking.push_back(parameter.name);
    }
  }

  std::string kept;
  bool is_first = true;
  bool found = false;
  std::string_view rest = address.query;
  while (true) {
    const size_t end = rest.find('&');
    const std::string_view parameter = rest.substr(0, end);
    // One with no value tracks nobody.
    const size_t equals = parameter.find('=');
    if (equals != std::string_view::npos && equals + 1 < parameter.size() &&
        std::ranges::contains(tracking, parameter.substr(0, equals))) {
      found = true;
    } else {
      if (!is_first) {
        kept += '&';
      }
      is_first = false;
      kept += parameter;
    }
    if (end == std::string_view::npos) {
      break;
    }
    rest.remove_prefix(end + 1);
  }
  if (!found) {
    return std::nullopt;
  }
  return kept;
}

}  // namespace clair
