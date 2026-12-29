// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_TRACKING_PARAMETERS_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_TRACKING_PARAMETERS_H_

#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "base/memory/ref_counted.h"
#include "base/memory/scoped_refptr.h"
#include "components/clair_content_blocking/core/tracking_rules.h"

class GURL;

namespace blink {
class URLLoaderThrottle;
}  // namespace blink

namespace network {
struct ResourceRequest;
}  // namespace network

namespace url {
class Origin;
}  // namespace url

namespace clair {

// Takes the parameters that only track the user off addresses (content-blocking
// spec, "Tracking parameters taken off addresses"), where Brave does: when one
// site sends the user, or a request, to another. It never changes, so any
// thread may use it.
class TrackingParameters
    : public base::RefCountedThreadSafe<TrackingParameters> {
 public:
  // From the text of native/ContentBlocking/query-filter.json. What can't be
  // read of it is left out.
  static scoped_refptr<const TrackingParameters> Parse(std::string_view json);

  TrackingParameters(const TrackingParameters&) = delete;
  TrackingParameters& operator=(const TrackingParameters&) = delete;

  // The address a new request for `url` should go to instead, or nullopt when
  // `url` will do. `initiator` is who asks: nullopt for the user.
  std::optional<GURL> ForRequest(
      const GURL& url,
      const std::string& method,
      const std::optional<url::Origin>& initiator) const;

  // The same for a redirect from `source` to `url`.
  std::optional<GURL> ForRedirect(const GURL& url,
                                  const std::string& method,
                                  const GURL& source) const;

 private:
  friend class base::RefCountedThreadSafe<TrackingParameters>;

  explicit TrackingParameters(std::vector<TrackingRule> rules);
  ~TrackingParameters();

  std::optional<GURL> Without(const GURL& url, const std::string& method) const;

  const std::vector<TrackingRule> rules_;
};

// What engine/patches/clair/content-blocking-requests.patch calls, in
// ChromeContentBrowserClient::CreateURLLoaderThrottles: adds what takes the
// tracking parameters off the address a tab or a frame goes to, when they're to
// go. FilterRequests() has the redirects and the other requests. A page's
// address is changed here, before a service worker can answer for it, and so
// that the tab shows the address without them.
void FilterNavigation(
    const network::ResourceRequest& request,
    std::vector<std::unique_ptr<blink::URLLoaderThrottle>>& throttles);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_TRACKING_PARAMETERS_H_
