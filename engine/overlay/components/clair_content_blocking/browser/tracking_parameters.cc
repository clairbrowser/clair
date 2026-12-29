// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/tracking_parameters.h"

#include <utility>

#include "base/json/json_reader.h"
#include "base/logging.h"
#include "base/values.h"
#include "components/clair_content_blocking/browser/content_blocking_service.h"
#include "components/clair_content_blocking/browser/sites.h"
#include "net/base/isolation_info.h"
#include "net/base/registry_controlled_domains/registry_controlled_domain.h"
#include "net/http/http_request_headers.h"
#include "services/network/public/cpp/resource_request.h"
#include "services/network/public/mojom/fetch_api.mojom.h"
#include "third_party/blink/public/common/loader/url_loader_throttle.h"
#include "url/gurl.h"
#include "url/origin.h"

namespace clair {

namespace {

using net::registry_controlled_domains::INCLUDE_PRIVATE_REGISTRIES;
using net::registry_controlled_domains::SameDomainOrHost;

// Nullopt when the rule lacks the list or it has something else than strings.
std::optional<std::vector<std::string>> StringsOf(const base::DictValue& rule,
                                                  std::string_view key) {
  const base::ListValue* list = rule.FindList(key);
  if (!list) {
    return std::nullopt;
  }
  std::vector<std::string> strings;
  for (const base::Value& value : *list) {
    if (!value.is_string()) {
      return std::nullopt;
    }
    strings.push_back(value.GetString());
  }
  return strings;
}

class AddressThrottle : public blink::URLLoaderThrottle {
 public:
  explicit AddressThrottle(GURL url) : url_(std::move(url)) {}

  // blink::URLLoaderThrottle:
  void WillStartRequest(network::ResourceRequest* request,
                        bool* defer) override {
    // The loader makes this a redirect to there.
    request->url = url_;
  }

 private:
  const GURL url_;
};

}  // namespace

// static
scoped_refptr<const TrackingParameters> TrackingParameters::Parse(
    std::string_view json) {
  std::vector<TrackingRule> rules;
  const std::optional<base::ListValue> list =
      base::JSONReader::ReadList(json, base::JSON_PARSE_RFC);
  if (!list) {
    LOG(ERROR) << "Clair content blocking: can't read the tracking parameters";
  } else {
    for (const base::Value& value : *list) {
      const base::DictValue* rule = value.GetIfDict();
      std::optional<std::vector<std::string>> include, exclude, parameters;
      if (rule) {
        include = StringsOf(*rule, "include");
        exclude = StringsOf(*rule, "exclude");
        parameters = StringsOf(*rule, "params");
      }
      if (include && exclude && parameters) {
        rules.push_back({.include = *std::move(include),
                         .exclude = *std::move(exclude),
                         .parameters = *std::move(parameters)});
      }
    }
  }
  return base::WrapRefCounted(new TrackingParameters(std::move(rules)));
}

TrackingParameters::TrackingParameters(std::vector<TrackingRule> rules)
    : rules_(std::move(rules)) {}

TrackingParameters::~TrackingParameters() = default;

std::optional<GURL> TrackingParameters::ForRequest(
    const GURL& url,
    const std::string& method,
    const std::optional<url::Origin>& initiator) const {
  // A site's own links have only what it needs itself.
  if (initiator &&
      SameDomainOrHost(url, *initiator, INCLUDE_PRIVATE_REGISTRIES)) {
    return std::nullopt;
  }
  return Without(url, method);
}

std::optional<GURL> TrackingParameters::ForRedirect(const GURL& url,
                                                    const std::string& method,
                                                    const GURL& source) const {
  if (SameDomainOrHost(url, source, INCLUDE_PRIVATE_REGISTRIES) ||
      // Chromium takes no address with a password in place of a redirect's.
      url.has_username() || url.has_password()) {
    return std::nullopt;
  }
  return Without(url, method);
}

std::optional<GURL> TrackingParameters::Without(
    const GURL& url,
    const std::string& method) const {
  if (!url.is_valid() || !url.SchemeIsHTTPOrHTTPS() || !url.has_query() ||
      method != net::HttpRequestHeaders::kGetMethod) {
    return std::nullopt;
  }
  const std::optional<std::string> query =
      WithoutTracking({.spec = url.spec(),
                       .scheme = url.scheme(),
                       .host = url.host(),
                       .path = url.path(),
                       .query = url.query()},
                      rules_);
  if (!query) {
    return std::nullopt;
  }
  GURL::Replacements replacements;
  if (query->empty()) {
    replacements.ClearQuery();
  } else {
    replacements.SetQueryStr(*query);
  }
  return url.ReplaceComponents(replacements);
}

void FilterNavigation(
    const network::ResourceRequest& request,
    std::vector<std::unique_ptr<blink::URLLoaderThrottle>>& throttles) {
  const ContentBlockingService* service = ContentBlockingService::Get();
  const TrackingParameters* parameters = service->tracking_parameters();
  if (!parameters || request.mode != network::mojom::RequestMode::kNavigate) {
    return;
  }
  if (request.is_outermost_main_frame) {
    if (service->IsExcluded(SiteOf(request.url))) {
      return;
    }
  } else {
    // The page the frame is in counts.
    const std::optional<url::Origin> top =
        request.trusted_params
            ? request.trusted_params->isolation_info.top_frame_origin()
            : std::nullopt;
    if (!top || IsBrowserOrigin(*top) || service->IsExcluded(SiteOf(*top)) ||
        (request.request_initiator &&
         IsBrowserOrigin(*request.request_initiator))) {
      return;
    }
  }

  // Chromium starts over after a redirect from a service worker, which
  // FilterRequests() doesn't see.
  const std::vector<GURL>& chain = request.navigation_redirect_chain;
  std::optional<GURL> url =
      chain.size() > 1
          ? parameters->ForRedirect(request.url, request.method,
                                    chain[chain.size() - 2])
          : parameters->ForRequest(request.url, request.method,
                                   request.request_initiator);
  if (url) {
    throttles.push_back(std::make_unique<AddressThrottle>(*std::move(url)));
  }
}

}  // namespace clair
