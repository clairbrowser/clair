// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_REQUEST_FILTER_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_REQUEST_FILTER_H_

#include "base/functional/callback_forward.h"
#include "content/public/browser/content_browser_client.h"

class GURL;

namespace content {
class RenderFrameHost;
}  // namespace content

namespace net {
class IsolationInfo;
}  // namespace net

namespace network {
class URLLoaderFactoryBuilder;
}  // namespace network

namespace url {
class Origin;
}  // namespace url

// What engine/patches/clair/content-blocking-requests.patch calls: Chromium's
// requests for pages, handed to Clair's content blocking. Which requests are
// blocked is decided here and in the lists.

namespace clair {

// ChromeContentBrowserClient::WillCreateURLLoaderFactory, after the
// extensions' own: filters the requests of the factory being made when they
// are a page's, and does nothing while no list is on. The parameters are that
// function's.
void FilterRequests(
    content::RenderFrameHost* frame,
    content::ContentBrowserClient::URLLoaderFactoryType type,
    const url::Origin& request_initiator,
    const net::IsolationInfo& isolation_info,
    network::URLLoaderFactoryBuilder& factory_builder);

// WebSocketConnectorImpl::Connect, through ChromeContentBrowserClient: whether
// a page, frame or worker of `origin` may open a WebSocket to `url`. Answers at
// once while no list is on.
void FilterWebSocket(const GURL& url,
                     const url::Origin& origin,
                     const net::IsolationInfo& isolation_info,
                     base::OnceCallback<void(bool allowed)> callback);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_REQUEST_FILTER_H_
