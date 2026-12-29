// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/page_filter_host.h"

#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "base/functional/bind.h"
#include "base/memory/raw_ref.h"
#include "base/task/sequenced_task_runner.h"
#include "components/clair_content_blocking/browser/content_blocking_service.h"
#include "components/clair_content_blocking/browser/filter_checker.h"
#include "components/clair_content_blocking/browser/filter_engine.h"
#include "components/clair_content_blocking/browser/sites.h"
#include "components/clair_content_blocking/common/page_filter.mojom.h"
#include "content/public/browser/render_frame_host.h"
#include "mojo/public/cpp/bindings/self_owned_receiver.h"
#include "url/gurl.h"
#include "url/origin.h"

namespace clair {

namespace {

// Lives on the check sequence, as long as the frame's end.
class PageFilterHostImpl : public mojom::PageFilterHost {
 public:
  // `page_site` is the site of the page a frame is in. Nullopt for a page's own
  // frame: what the browser knows of it names the page before, while the frame
  // commits the next.
  PageFilterHostImpl(const FilterChecker& checker,
                     std::optional<std::string> page_site)
      : checker_(checker), page_site_(std::move(page_site)) {}

  // mojom::PageFilterHost:
  void GetPageFilter(const GURL& url, GetPageFilterCallback callback) override {
    if (!checker_->engine() ||
        checker_->IsExcluded(page_site_ ? *page_site_ : SiteOf(url))) {
      std::move(callback).Run(nullptr);
      return;
    }
    FilterEngine::PageResources resources =
        checker_->engine()->ResourcesFor(url);
    auto filter = mojom::PageFilter::New();
    filter->hide_selectors = std::move(resources.hide_selectors);
    for (auto& [selector, style] : resources.style_rules) {
      filter->style_rules.push_back(
          mojom::StyleRule::New(std::move(selector), std::move(style)));
    }
    filter->procedural_rules = std::move(resources.procedural_actions);
    filter->exceptions = std::move(resources.exceptions);
    filter->script = std::move(resources.injected_script);
    filter->generic_hide_disabled = resources.generic_hide_disabled;
    std::move(callback).Run(std::move(filter));
  }

  void GetGenericSelectors(const std::vector<std::string>& classes,
                           const std::vector<std::string>& ids,
                           const std::vector<std::string>& exceptions,
                           GetGenericSelectorsCallback callback) override {
    std::move(callback).Run(
        checker_->engine()
            ? checker_->engine()->GenericSelectors(classes, ids, exceptions)
            : std::vector<std::string>());
  }

 private:
  const raw_ref<const FilterChecker> checker_;
  const std::optional<std::string> page_site_;
};

}  // namespace

void BindPageFilterHost(content::RenderFrameHost* frame,
                        mojo::PendingReceiver<mojom::PageFilterHost> receiver) {
  ContentBlockingService* service = ContentBlockingService::Get();
  if (!service->IsOn()) {
    return;
  }
  std::optional<std::string> page_site;
  if (frame->GetParentOrOuterDocument()) {
    const url::Origin& page =
        frame->GetOutermostMainFrame()->GetLastCommittedOrigin();
    if (IsBrowserOrigin(page)) {
      return;
    }
    page_site = SiteOf(page);
  }
  service->check_runner()->PostTask(
      FROM_HERE,
      base::BindOnce(
          [](const FilterChecker* checker, std::optional<std::string> page_site,
             mojo::PendingReceiver<mojom::PageFilterHost> receiver) {
            mojo::MakeSelfOwnedReceiver(std::make_unique<PageFilterHostImpl>(
                                            *checker, std::move(page_site)),
                                        std::move(receiver));
          },
          base::Unretained(service->checker()), std::move(page_site),
          std::move(receiver)));
}

}  // namespace clair
