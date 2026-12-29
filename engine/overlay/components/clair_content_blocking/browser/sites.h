// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_SITES_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_SITES_H_

#include <string>

class GURL;

namespace url {
class Origin;
}  // namespace url

namespace clair {

// The site of `url`, as -[ClairHost siteForURL:] gives it: its registrable
// domain, private registries included, or else its host. Empty without a host.
std::string SiteOf(const GURL& url);

// The address of `origin`: of what it comes from when it's opaque, as a
// sandboxed page's is. Empty when that isn't known.
GURL AddressOf(const url::Origin& origin);

// SiteOf() that address.
std::string SiteOf(const url::Origin& origin);

// Whether `origin` is one of the browser's own pages or an extension, whose
// requests blocking leaves alone (content-blocking spec, "Where blocking
// applies").
bool IsBrowserOrigin(const url::Origin& origin);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_SITES_H_
