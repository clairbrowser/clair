// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_PAGE_CAPTURE_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_PAGE_CAPTURE_H_

#include <memory>
#include <vector>

#include "base/files/file_path.h"
#include "base/functional/callback.h"
#include "base/functional/callback_helpers.h"
#include "base/memory/ref_counted.h"
#include "base/memory/weak_ptr.h"
#include "base/task/sequenced_task_runner.h"
#include "base/time/time.h"
#include "base/timer/timer.h"
#include "base/values.h"
#include "components/paint_preview/browser/paint_preview_base_service.h"
#include "components/paint_preview/public/paint_preview_compositor_client.h"
#include "components/paint_preview/public/paint_preview_compositor_service.h"
#include "components/services/paint_preview_compositor/public/mojom/paint_preview_compositor.mojom.h"
#include "content/public/browser/web_contents_observer.h"
#include "content/public/browser/web_contents_user_data.h"
#include "third_party/skia/include/core/SkBitmap.h"
#include "ui/gfx/geometry/size.h"

namespace content {
class WebContents;
}  // namespace content

namespace clair {

// A picture of a page from its top to its bottom, however little of it the
// window shows (page-capture). Chromium's Paint Preview records the page's
// drawing, and a sandboxed process turns the recording into pixels, a slice at
// a time. DevTools' own full-page screenshot resizes the page's view instead,
// which the page notices, and never came back for a page of 27,000 points.
//
// The page is first scrolled through, for what it loads on scroll, and then
// recorded from its top, where a fixed header belongs. It takes no input from
// the user meanwhile, and is scrolled back afterwards, however this ends.
//
// One per page, kept on its WebContents, so it goes with the tab.
class PageCapture : public content::WebContentsUserData<PageCapture>,
                    public content::WebContentsObserver {
 public:
  enum class Result {
    // The picture is in the file.
    kDone,
    // The page couldn't be captured, or went elsewhere meanwhile.
    kFailed,
    // The tab closed.
    kTabClosed,
  };
  using DoneCallback = base::OnceCallback<void(Result)>;

  // Takes the page's input away, and waits for Run(). `done` runs once,
  // whether or not Run() is called. Null, with `done` told it failed, while
  // the page is being captured already.
  static base::WeakPtr<PageCapture> Prepare(content::WebContents* contents,
                                            const base::FilePath& file,
                                            DoneCallback done);
  // Whether the page can be captured: not a PDF, whose viewer scrolls inside
  // the page, a crashed page, nor a tab whose first page hasn't loaded. A script
  // in that one's empty document would have Chromium hide the address it's
  // loading, as it does for a page that another one writes into.
  static bool CanCapture(content::WebContents* contents);
  // Whether `contents`, which may be null, is being captured.
  static bool IsCapturing(content::WebContents* contents);

  PageCapture(const PageCapture&) = delete;
  PageCapture& operator=(const PageCapture&) = delete;
  ~PageCapture() override;

  // Scrolls through the page, and writes its picture to the file.
  void Run();

 private:
  friend class content::WebContentsUserData<PageCapture>;
  class PageHold;
  class Picture;
  using Compositor = paint_preview::mojom::PaintPreviewCompositor;

  PageCapture(content::WebContents* contents,
              const base::FilePath& file,
              DoneCallback done);

  // Runs `script` in the page, out of the page's own reach.
  void Ask(const std::u16string& script,
           base::OnceCallback<void(base::Value)> answer);

  void OnMeasured(base::Value answer);
  void ScrollOn();
  void BackToTop();
  void AskWhetherImagesLoaded();
  void OnImagesLoaded(base::Value answer);
  void Record();
  void OnRecorded(
      paint_preview::PaintPreviewBaseService::CaptureStatus status,
      std::unique_ptr<paint_preview::CaptureResult> recording);
  void OnCompositorStarted();
  void OnComposited(
      Compositor::BeginCompositeStatus status,
      paint_preview::mojom::PaintPreviewBeginCompositeResponsePtr response);
  void NextSlice(bool drawn);
  void OnSlice(Compositor::BitmapStatus status, const SkBitmap& slice);
  void OnWritten(bool written);

  // Ends the capture and deletes this.
  void Fail();
  void End(Result result);

  // content::WebContentsObserver:
  void PrimaryPageChanged(content::Page& page) override;
  void DidFinishNavigation(content::NavigationHandle* navigation) override;
  void PrimaryMainFrameRenderProcessGone(
      base::TerminationStatus status) override;
  void WebContentsDestroyed() override;

  const base::FilePath file_;
  DoneCallback done_;
  bool running_ = false;
  bool ending_ = false;

  // The page, held still for the user until this ends.
  std::unique_ptr<PageHold> hold_;
  // How far the page is scrolled through, to where, and how fast, in points.
  double scrolled_ = 0;
  double bottom_ = 0;
  double step_ = 0;
  base::TimeDelta pause_;
  // When to stop scrolling, and when to stop waiting for images.
  base::TimeTicks scroll_until_;
  base::TimeTicks settle_until_;
  base::OneShotTimer timer_;
  // Ends the capture when it gets no further.
  base::OneShotTimer give_up_;

  paint_preview::PaintPreviewBaseService recorder_;
  std::unique_ptr<paint_preview::PaintPreviewCompositorService,
                  base::OnTaskRunnerDeleter>
      compositor_service_;
  std::unique_ptr<paint_preview::PaintPreviewCompositorClient,
                  base::OnTaskRunnerDeleter>
      compositor_;
  paint_preview::mojom::PaintPreviewBeginCompositeRequestPtr recording_;

  // The picture's size in pixels, and how much smaller that is than the
  // page's on the screen.
  gfx::Size size_;
  float scale_ = 1;
  int next_row_ = 0;
  // Off the UI thread, with the picture's pixels.
  scoped_refptr<base::SequencedTaskRunner> background_;
  scoped_refptr<Picture> picture_;

  base::WeakPtrFactory<PageCapture> weak_factory_{this};

  WEB_CONTENTS_USER_DATA_KEY_DECL();
};

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_PAGE_CAPTURE_H_
