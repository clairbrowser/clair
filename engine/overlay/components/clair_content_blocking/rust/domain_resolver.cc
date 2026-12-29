// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/rust/domain_resolver.h"

#include <string>
#include <string_view>

#include "net/base/registry_controlled_domains/registry_controlled_domain.h"
#include "net/base/url_util.h"
#include "url/url_canon.h"

namespace clair::adblock {

namespace {

constexpr auto kPrivateRegistries =
    net::registry_controlled_domains::INCLUDE_PRIVATE_REGISTRIES;

}  // namespace

size_t DomainStart(rust::Str host) {
  const std::string_view view(host.data(), host.size());
  // Empty for an IP address, and for a host with no registry.
  const std::string domain =
      net::registry_controlled_domains::GetDomainAndRegistry(
          view, kPrivateRegistries);
  return !domain.empty() && view.ends_with(domain) ? view.size() - domain.size()
                                                   : 0;
}

bool IsRegistry(rust::Str host) {
  const std::string_view view(host.data(), host.size());
  // `host` is whatever a list's rule says, and Chromium's function below
  // crashes on a host that isn't canonical or is an IP address.
  url::CanonHostInfo info;
  if (view.empty() || net::CanonicalizeHost(view, &info) != view ||
      info.family != url::CanonHostInfo::NEUTRAL) {
    return false;
  }
  return !view.contains('.') ||
         net::registry_controlled_domains::HostIsRegistryIdentifier(
             view, kPrivateRegistries);
}

}  // namespace clair::adblock
