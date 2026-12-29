// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_POPUP_FILTER_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_POPUP_FILTER_H_

class GURL;

namespace content {
class NavigationThrottleRegistry;
class RenderFrameHost;
class WebContents;
struct GlobalRenderFrameHostId;
}  // namespace content

// What engine/patches/clair/content-blocking-popups.patch calls: the windows
// pages open, handed to Clair's content blocking.

namespace clair {

// ChromeContentBrowserClient::CanCreateWindow: whether a list stops `opener`
// from opening `url`. `user_chose` says the user held the keys that open a
// link elsewhere, so the window is theirs and not a pop-up.
bool BlocksNewWindow(content::RenderFrameHost* opener,
                     const GURL& url,
                     bool user_chose);

// BrowserWebContentsDelegate::WebContentsCreated, which follows
// BlocksNewWindow() for the same window: has the window watched until it shows
// a page, since many open blank or on an address that redirects to the ad.
void WatchNewWindow(const content::GlobalRenderFrameHostId& opener_id,
                    content::WebContents* new_contents);

// chrome_content_browser_client_navigation_throttles.cc: adds a throttle to a
// watched window's navigations, which closes it when a list blocks where it
// goes.
void MaybeAddPopupThrottle(content::NavigationThrottleRegistry& registry);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_POPUP_FILTER_H_
