// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_RENDERER_PAGE_FILTER_AGENT_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_RENDERER_PAGE_FILTER_AGENT_H_

#include <stdint.h>

#include <string>
#include <vector>

#include "base/memory/weak_ptr.h"
#include "components/clair_content_blocking/common/page_filter.mojom.h"
#include "content/public/renderer/render_frame_observer.h"
#include "content/public/renderer/render_frame_observer_tracker.h"
#include "mojo/public/cpp/bindings/remote.h"

class GURL;

namespace clair {

// Hides what filter lists hide in a frame's documents and runs their scriptlets
// (content-blocking spec, "Ads hidden in pages"). It asks the browser as each
// document commits. When there is nothing to do then, that document is left
// alone for good, whatever is turned on later.
class PageFilterAgent
    : public content::RenderFrameObserver,
      public content::RenderFrameObserverTracker<PageFilterAgent> {
 public:
  // ChromeContentRendererClient::RenderFrameCreated. Its scripts run in the
  // isolated world `world_id`, which nothing else uses. It deletes itself with
  // the frame.
  static void Create(content::RenderFrame* frame, int32_t world_id);

  // ChromeContentRendererClient::RunScriptsAtDocumentStart: before the page's
  // first script. False when a script it ran removed the frame, which is gone.
  static bool RunAtDocumentStart(content::RenderFrame* frame);

  PageFilterAgent(const PageFilterAgent&) = delete;
  PageFilterAgent& operator=(const PageFilterAgent&) = delete;

 private:
  PageFilterAgent(content::RenderFrame* frame, int32_t world_id);
  ~PageFilterAgent() override;

  // content::RenderFrameObserver:
  void ReadyToCommitNavigation(
      blink::WebDocumentLoader* document_loader) override;
  void OnDestruct() override;

  // Gets the frame's document its filter and hides what a stylesheet can.
  void Prepare(const GURL& url);
  void RunScripts();
  void RunPageScript();

  void AddStyle(const std::string& css);
  void HideSelectors(const std::vector<std::string>& selectors);
  // What page_filter.js calls.
  void AskForSelectors(const std::vector<std::string>& classes,
                       const std::vector<std::string>& ids);

  const int32_t world_id_;
  mojo::Remote<mojom::PageFilterHost> host_;

  // The document's. Null when there is nothing to do in it.
  mojom::PageFilterPtr filter_;
  // Whether the document was asked for, and whether its scripts have run.
  bool prepared_ = false;
  bool scripts_ran_ = false;

  // For the answers and calls that belong to one document.
  base::WeakPtrFactory<PageFilterAgent> document_weak_factory_{this};
  base::WeakPtrFactory<PageFilterAgent> weak_factory_{this};
};

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_RENDERER_PAGE_FILTER_AGENT_H_
