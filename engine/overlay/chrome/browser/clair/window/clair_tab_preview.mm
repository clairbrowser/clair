// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_tab_preview.h"

#include <algorithm>
#include <cmath>
#include <utility>

#include "content/public/browser/web_contents.h"
#include "skia/ext/image_operations.h"
#include "third_party/skia/include/core/SkRect.h"

ClairTabPreview::ClairTabPreview(content::WebContents* contents)
    : content::WebContentsUserData<ClairTabPreview>(*contents) {}

ClairTabPreview::~ClairTabPreview() = default;

// static
void ClairTabPreview::Keep(content::WebContents* contents,
                           const SkBitmap& copy,
                           double share) {
  if (!contents) {
    return;
  }
  const double aspect = kAspect * std::clamp(share, 0.05, 1.0);
  const double width = std::min<double>(kMaxWidth, kMaxHeight * aspect);
  SkBitmap preview =
      CutFromTop(copy, gfx::Size(static_cast<int>(std::lround(width)),
                                 static_cast<int>(std::lround(width / aspect))));
  if (preview.drawsNothing()) {
    return;
  }
  GetOrCreateForWebContents(contents)->bitmap_ = std::move(preview);
}

// static
SkBitmap ClairTabPreview::Get(content::WebContents* contents) {
  ClairTabPreview* preview = contents ? FromWebContents(contents) : nullptr;
  return preview ? preview->bitmap_ : SkBitmap();
}

// static
SkBitmap ClairTabPreview::CutFromTop(const SkBitmap& copy,
                                     const gfx::Size& size) {
  if (copy.drawsNothing() || size.IsEmpty()) {
    return SkBitmap();
  }
  // The page's top, filling the card (`tab-switcher` "Cards"): a page taller in
  // shape loses its bottom, and a wider one its two sides equally.
  const double aspect = static_cast<double>(size.width()) / size.height();
  const int width = std::clamp(
      static_cast<int>(std::lround(copy.height() * aspect)), 1, copy.width());
  const int height = std::clamp(
      static_cast<int>(std::lround(copy.width() / aspect)), 1, copy.height());
  SkBitmap top;
  if (!copy.extractSubset(&top, SkIRect::MakeXYWH((copy.width() - width) / 2, 0,
                                                  width, height))) {
    return SkBitmap();
  }
  if (width <= size.width()) {
    // A bitmap of its own, so the whole page's copy can go.
    SkBitmap own;
    if (!own.tryAllocPixels(top.info()) ||
        !top.readPixels(own.pixmap(), 0, 0)) {
      return SkBitmap();
    }
    own.setImmutable();
    return own;
  }
  SkBitmap scaled = skia::ImageOperations::Resize(
      top, skia::ImageOperations::RESIZE_GOOD, size.width(), size.height());
  scaled.setImmutable();
  return scaled;
}

WEB_CONTENTS_USER_DATA_KEY_IMPL(ClairTabPreview);
