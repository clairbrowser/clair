// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/sites.h"

#include <string_view>

#include "base/containers/fixed_flat_set.h"
#include "net/base/registry_controlled_domains/registry_controlled_domain.h"
#include "url/gurl.h"
#include "url/origin.h"

namespace clair {

std::string SiteOf(const GURL& url) {
  std::string site = net::registry_controlled_domains::GetDomainAndRegistry(
      url, net::registry_controlled_domains::INCLUDE_PRIVATE_REGISTRIES);
  return site.empty() ? std::string(url.HostNoBrackets()) : site;
}

GURL AddressOf(const url::Origin& origin) {
  return origin.GetTupleOrPrecursorTupleIfOpaque().GetURL();
}

std::string SiteOf(const url::Origin& origin) {
  return SiteOf(AddressOf(origin));
}

bool IsBrowserOrigin(const url::Origin& origin) {
  static constexpr auto kSchemes = base::MakeFixedFlatSet<std::string_view>(
      {"chrome", "chrome-extension", "chrome-search", "chrome-untrusted",
       "devtools"});
  return kSchemes.contains(origin.GetTupleOrPrecursorTupleIfOpaque().scheme());
}

}  // namespace clair
