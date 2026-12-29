// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/popup_filter.h"

#include <memory>
#include <utility>

#include "base/functional/bind.h"
#include "base/memory/weak_ptr.h"
#include "base/task/sequenced_task_runner.h"
#include "components/clair_content_blocking/browser/content_blocking_service.h"
#include "components/clair_content_blocking/browser/sites.h"
#include "content/public/browser/global_routing_id.h"
#include "content/public/browser/navigation_handle.h"
#include "content/public/browser/navigation_throttle.h"
#include "content/public/browser/navigation_throttle_registry.h"
#include "content/public/browser/render_frame_host.h"
#include "content/public/browser/web_contents.h"
#include "content/public/browser/web_contents_observer.h"
#include "content/public/browser/web_contents_user_data.h"
#include "url/gurl.h"
#include "url/origin.h"

namespace clair {

namespace {

// Whether the window BlocksNewWindow() last let through is one the user asked
// for. WebContentsCreated follows it in the same call, and isn't told.
bool g_user_chose_window = false;

// The address of the page `frame` is in, as rules mean it: a frame's pop-up is
// its page's. Empty when the page may open anything.
GURL FilteredOpener(content::RenderFrameHost* frame) {
  const ContentBlockingService* service = ContentBlockingService::Get();
  if (!frame || !service->IsOn()) {
    return GURL();
  }
  const url::Origin& top =
      frame->GetOutermostMainFrame()->GetLastCommittedOrigin();
  return IsBrowserOrigin(top) || service->IsExcluded(SiteOf(top))
             ? GURL()
             : AddressOf(top);
}

// The mark on a window a page opened, until it shows its first page.
class WatchedWindow : public content::WebContentsObserver,
                      public content::WebContentsUserData<WatchedWindow> {
 public:
  ~WatchedWindow() override = default;

  const GURL& opener() const { return opener_; }

  // content::WebContentsObserver:
  void DidFinishNavigation(content::NavigationHandle* handle) override {
    if (handle->IsInPrimaryMainFrame() && handle->HasCommitted() &&
        handle->GetURL().SchemeIsHTTPOrHTTPS()) {
      web_contents()->RemoveUserData(UserDataKey());
      // `this` is gone.
    }
  }

 private:
  friend class content::WebContentsUserData<WatchedWindow>;
  WatchedWindow(content::WebContents* contents, GURL opener)
      : content::WebContentsObserver(contents),
        content::WebContentsUserData<WatchedWindow>(*contents),
        opener_(std::move(opener)) {}

  const GURL opener_;

  WEB_CONTENTS_USER_DATA_KEY_DECL();
};

WEB_CONTENTS_USER_DATA_KEY_IMPL(WatchedWindow);

class PopupThrottle : public content::NavigationThrottle {
 public:
  PopupThrottle(content::NavigationThrottleRegistry& registry, GURL opener)
      : content::NavigationThrottle(registry), opener_(std::move(opener)) {}

  // content::NavigationThrottle:
  ThrottleCheckResult WillStartRequest() override { return Check(); }
  ThrottleCheckResult WillRedirectRequest() override { return Check(); }
  const char* GetNameForLogging() override { return "ClairPopupThrottle"; }

 private:
  ThrottleCheckResult Check() {
    if (!ContentBlockingService::Get()->BlocksPopup(
            navigation_handle()->GetURL(), opener_)) {
      return PROCEED;
    }
    // Once the navigation is done with: closing the window deletes it.
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE,
        base::BindOnce(&content::WebContents::ClosePage,
                       navigation_handle()->GetWebContents()->GetWeakPtr()));
    return CANCEL_AND_IGNORE;
  }

  const GURL opener_;
};

}  // namespace

bool BlocksNewWindow(content::RenderFrameHost* opener,
                     const GURL& url,
                     bool user_chose) {
  g_user_chose_window = user_chose;
  if (user_chose) {
    return false;
  }
  const GURL source = FilteredOpener(opener);
  return !source.is_empty() &&
         ContentBlockingService::Get()->BlocksPopup(url, source);
}

void WatchNewWindow(const content::GlobalRenderFrameHostId& opener_id,
                    content::WebContents* new_contents) {
  if (std::exchange(g_user_chose_window, false)) {
    return;
  }
  GURL source = FilteredOpener(content::RenderFrameHost::FromID(opener_id));
  if (!source.is_empty()) {
    WatchedWindow::CreateForWebContents(new_contents, std::move(source));
  }
}

void MaybeAddPopupThrottle(content::NavigationThrottleRegistry& registry) {
  content::NavigationHandle& handle = registry.GetNavigationHandle();
  // Where the user sends the window themselves is theirs to choose.
  if (!handle.IsInPrimaryMainFrame() || !handle.IsRendererInitiated()) {
    return;
  }
  if (const auto* window =
          WatchedWindow::FromWebContents(handle.GetWebContents())) {
    registry.AddThrottle(
        std::make_unique<PopupThrottle>(registry, window->opener()));
  }
}

}  // namespace clair
