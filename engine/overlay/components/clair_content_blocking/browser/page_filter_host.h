// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_PAGE_FILTER_HOST_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_PAGE_FILTER_HOST_H_

#include "components/clair_content_blocking/common/page_filter.mojom-forward.h"
#include "mojo/public/cpp/bindings/pending_receiver.h"

namespace content {
class RenderFrameHost;
}  // namespace content

namespace clair {

// chrome_browser_interface_binders.cc: answers what `frame` asks about its
// documents, from the check sequence. While no list is on it drops the
// receiver, which the frame takes as nothing to do.
void BindPageFilterHost(content::RenderFrameHost* frame,
                        mojo::PendingReceiver<mojom::PageFilterHost> receiver);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_PAGE_FILTER_HOST_H_
