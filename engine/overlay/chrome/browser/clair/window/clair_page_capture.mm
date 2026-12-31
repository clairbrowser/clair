// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_page_capture.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <optional>
#include <string>
#include <utility>

#include "base/containers/span.h"
#include "base/files/file_util.h"
#include "base/functional/bind.h"
#include "base/logging.h"
#include "base/numerics/byte_conversions.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/utf_string_conversions.h"
#include "base/task/thread_pool.h"
#include "chrome/common/chrome_isolated_world_ids.h"
#include "components/paint_preview/browser/compositor_utils.h"
#include "components/paint_preview/common/recording_map.h"
#include "components/pdf/common/constants.h"
#include "content/public/browser/browser_context.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/navigation_handle.h"
#include "content/public/browser/render_frame_host.h"
#include "content/public/browser/render_widget_host_view.h"
#include "content/public/browser/weak_document_ptr.h"
#include "content/public/browser/web_contents.h"
#include "mojo/public/cpp/base/proto_wrapper.h"
#include "third_party/zlib/zlib.h"
#include "ui/base/page_transition_types.h"
#include "ui/gfx/codec/png_codec.h"
#include "ui/gfx/geometry/rect.h"

namespace clair {

namespace {

// How long scrolling through the page may take, with the wait for its images.
constexpr base::TimeDelta kScrollLimit = base::Seconds(8);
// Of that, the wait once the page is back at its top: at least the first, for
// what fades in, and up to the second while images load.
constexpr base::TimeDelta kSettleAtLeast = base::Milliseconds(500);
constexpr base::TimeDelta kSettleAtMost = base::Milliseconds(1500);
constexpr base::TimeDelta kImagesPoll = base::Milliseconds(100);
// The pause at each place on the way: long enough for a page to notice where
// it is, and shorter for a page with many.
constexpr base::TimeDelta kLongestPause = base::Milliseconds(120);
constexpr base::TimeDelta kShortestPause = base::Milliseconds(40);
// Each step, as a part of the window's height, and the least it may be.
constexpr double kStep = 0.8;
constexpr double kSmallestStep = 100;
// How long a capture may go without getting any further: it never will.
constexpr base::TimeDelta kGiveUpAfter = base::Seconds(30);
// For the page to draw itself where it was before the user sees it again.
constexpr base::TimeDelta kScrollBack = base::Milliseconds(100);
// The rows the compositor draws at a time.
constexpr int kSliceHeight = 4096;
// The largest picture, 640 MB of pixels: Preview needs about twice as much to
// show one.
constexpr double kMostPixels = 160'000'000;

constexpr char16_t kMeasure[] =
    u"(() => { const e = document.scrollingElement || document.documentElement;"
    u" return [scrollX, scrollY, innerHeight, e.scrollHeight]; })()";
// An image that's still to load because the page is far from it counts as not
// complete, so a page that grew has the whole wait.
constexpr char16_t kImagesLoaded[] =
    u"Array.from(document.images).every(image => image.complete)";

std::u16string ScrollTo(double x, double y) {
  return u"scrollTo({left: " + base::NumberToString16(x) + u", top: " +
         base::NumberToString16(y) + u", behavior: 'instant'})";
}

void RunInPage(content::RenderFrameHost* frame,
               const std::u16string& script,
               content::RenderFrameHost::JavaScriptResultCallback answer) {
  frame->ExecuteJavaScriptInIsolatedWorld(script, std::move(answer),
                                          ISOLATED_WORLD_ID_CHROME_INTERNAL);
}

// `png` with its resolution, so it opens at the page's size in points: a pHYs
// chunk right after the header, which is the first 33 bytes of every PNG.
// Chromium's encoder writes none.
void SetResolution(std::vector<uint8_t>& png, double pixels_per_point) {
  constexpr size_t kHeaderEnd = 33;
  if (png.size() < kHeaderEnd) {
    return;
  }
  // 72 points to the inch, and 39.37 inches to the metre.
  const auto per_metre =
      base::U32ToBigEndian(static_cast<uint32_t>(std::lround(
          pixels_per_point * 72 / 0.0254)));
  std::vector<uint8_t> chunk = {0, 0, 0, 9, 'p', 'H', 'Y', 's'};
  chunk.insert(chunk.end(), per_metre.begin(), per_metre.end());
  chunk.insert(chunk.end(), per_metre.begin(), per_metre.end());
  // The unit: the metre.
  chunk.push_back(1);
  const auto checked = base::span(chunk).subspan<4>();
  const auto checksum = base::U32ToBigEndian(static_cast<uint32_t>(
      crc32(0, checked.data(), static_cast<uInt>(checked.size()))));
  chunk.insert(chunk.end(), checksum.begin(), checksum.end());
  png.insert(png.begin() + kHeaderEnd, chunk.begin(), chunk.end());
}

}  // namespace

// Holds the page for a capture: awake, though the user goes to another tab,
// and deaf to them. Letting go scrolls it back to where they had it, if it's
// still the same document.
class PageCapture::PageHold {
 public:
  explicit PageHold(content::WebContents* contents)
      : document_(contents->GetPrimaryMainFrame()->GetWeakDocumentPtr()),
        // Not hidden: a page told it's hidden may load nothing on scroll.
        awake_(contents->IncrementCapturerCount(gfx::Size(),
                                                /*stay_hidden=*/false,
                                                /*stay_awake=*/true,
                                                /*is_activity=*/false)),
        deaf_(contents->IgnoreInputEvents(std::nullopt)) {}
  ~PageHold() { ScrollBack(); }

  void SetPlace(double x, double y) { place_ = {x, y}; }
  void ForgetPlace() { place_.reset(); }

  // Whether there was anything to scroll back.
  bool ScrollBack() {
    if (!place_) {
      return false;
    }
    const auto [x, y] = *std::exchange(place_, std::nullopt);
    content::RenderFrameHost* frame = document_.AsRenderFrameHostIfValid();
    // Nor in a page the tab has left: a script would take it out of the
    // back/forward cache.
    if (!frame || !frame->IsRenderFrameLive() || !frame->IsActive()) {
      return false;
    }
    RunInPage(frame, ScrollTo(x, y), base::DoNothing());
    return true;
  }

 private:
  const content::WeakDocumentPtr document_;
  std::optional<std::pair<double, double>> place_;
  base::ScopedClosureRunner awake_;
  content::WebContents::ScopedIgnoreInputEvents deaf_;
};

// The picture's pixels, which only the background sequence touches.
class PageCapture::Picture : public base::RefCountedThreadSafe<Picture> {
 public:
  // Draws `slice` from `row` down. False when there's no memory for the
  // picture.
  bool Draw(const gfx::Size& size, int row, const SkBitmap& slice) {
    if (bitmap_.empty() && !bitmap_.tryAllocPixels(SkImageInfo::MakeN32Premul(
                               size.width(), size.height()))) {
      return false;
    }
    return bitmap_.writePixels(slice.pixmap(), 0, row);
  }

  bool Write(const base::FilePath& file, double pixels_per_point) {
    std::optional<std::vector<uint8_t>> png =
        gfx::PNGCodec::EncodeBGRASkBitmap(bitmap_,
                                          // The encoder would copy all of it
                                          // first. It finds an opaque picture,
                                          // as a page's is, by itself.
                                          /*discard_transparency=*/false);
    bitmap_.reset();
    if (!png) {
      return false;
    }
    SetResolution(*png, pixels_per_point);
    // Empty and the user's own before the page is in it.
    return base::WriteFile(file, "") &&
           base::SetPosixFilePermissions(
               file, base::FILE_PERMISSION_READ_BY_USER |
                         base::FILE_PERMISSION_WRITE_BY_USER) &&
           base::WriteFile(file, *png);
  }

 private:
  friend class base::RefCountedThreadSafe<Picture>;
  ~Picture() = default;

  SkBitmap bitmap_;
};

// static
base::WeakPtr<PageCapture> PageCapture::Prepare(content::WebContents* contents,
                                                const base::FilePath& file,
                                                DoneCallback done) {
  if (FromWebContents(contents) || !CanCapture(contents)) {
    std::move(done).Run(Result::kFailed);
    return nullptr;
  }
  CreateForWebContents(contents, file, std::move(done));
  return FromWebContents(contents)->weak_factory_.GetWeakPtr();
}

// static
bool PageCapture::CanCapture(content::WebContents* contents) {
  return !contents->IsCrashed() &&
         !contents->GetController().IsInitialNavigation() &&
         contents->GetPrimaryMainFrame()->IsRenderFrameLive() &&
         contents->GetContentsMimeType() != pdf::kPDFMimeType;
}

// static
bool PageCapture::IsCapturing(content::WebContents* contents) {
  return contents && FromWebContents(contents);
}

PageCapture::PageCapture(content::WebContents* contents,
                         const base::FilePath& file,
                         DoneCallback done)
    : content::WebContentsUserData<PageCapture>(*contents),
      content::WebContentsObserver(contents),
      file_(file),
      done_(std::move(done)),
      hold_(std::make_unique<PageHold>(contents)),
      // In memory only, with no profile's folder, so incognito pages can be
      // captured too.
      recorder_(/*file_mixin=*/nullptr,
                /*policy=*/nullptr,
                contents->GetBrowserContext()->IsOffTheRecord()),
      compositor_service_(nullptr, base::OnTaskRunnerDeleter(nullptr)),
      compositor_(nullptr, base::OnTaskRunnerDeleter(nullptr)),
      background_(base::ThreadPool::CreateSequencedTaskRunner(
          {base::MayBlock(), base::TaskPriority::USER_VISIBLE,
           base::TaskShutdownBehavior::CONTINUE_ON_SHUTDOWN})),
      picture_(base::MakeRefCounted<Picture>()) {
  give_up_.Start(FROM_HERE, kGiveUpAfter,
                 base::BindOnce(&PageCapture::Fail, base::Unretained(this)));
}

PageCapture::~PageCapture() {
  // The pixels go where they're used.
  background_->ReleaseSoon(FROM_HERE, std::move(picture_));
}

void PageCapture::Run() {
  if (running_ || ending_) {
    return;
  }
  running_ = true;
  Ask(kMeasure,
      base::BindOnce(&PageCapture::OnMeasured, weak_factory_.GetWeakPtr()));
}

void PageCapture::Ask(const std::u16string& script,
                      base::OnceCallback<void(base::Value)> answer) {
  RunInPage(web_contents()->GetPrimaryMainFrame(), script, std::move(answer));
}

// --- Scrolling through the page ---

void PageCapture::OnMeasured(base::Value answer) {
  if (ending_) {
    return;
  }
  const base::ListValue* sizes = answer.GetIfList();
  std::array<double, 4> values = {};
  if (sizes && sizes->size() == values.size()) {
    for (size_t i = 0; i < values.size(); ++i) {
      values[i] = (*sizes)[i].GetIfDouble().value_or(0);
    }
  }
  const auto [x, y, height, bottom] = values;
  if (height <= 0 || bottom <= height) {
    // Nothing to scroll, or a document that can't.
    Record();
    return;
  }
  hold_->SetPlace(x, y);
  bottom_ = bottom;
  step_ = std::max(height * kStep, kSmallestStep);
  const base::TimeDelta limit = kScrollLimit - kSettleAtMost;
  pause_ = std::clamp(limit / std::ceil(bottom / step_), kShortestPause,
                      kLongestPause);
  scroll_until_ = base::TimeTicks::Now() + limit;
  ScrollOn();
}

void PageCapture::ScrollOn() {
  // Down to where the page ended at first: a feed that grows has no end.
  if (scrolled_ >= bottom_ || base::TimeTicks::Now() >= scroll_until_) {
    BackToTop();
    return;
  }
  Ask(ScrollTo(0, scrolled_), base::DoNothing());
  scrolled_ += step_;
  timer_.Start(FROM_HERE, pause_,
               base::BindOnce(&PageCapture::ScrollOn, base::Unretained(this)));
}

void PageCapture::BackToTop() {
  Ask(ScrollTo(0, 0), base::DoNothing());
  settle_until_ = base::TimeTicks::Now() + kSettleAtMost;
  timer_.Start(FROM_HERE, kSettleAtLeast,
               base::BindOnce(&PageCapture::AskWhetherImagesLoaded,
                              base::Unretained(this)));
}

void PageCapture::AskWhetherImagesLoaded() {
  if (base::TimeTicks::Now() >= settle_until_) {
    Record();
    return;
  }
  Ask(kImagesLoaded,
      base::BindOnce(&PageCapture::OnImagesLoaded, weak_factory_.GetWeakPtr()));
}

void PageCapture::OnImagesLoaded(base::Value answer) {
  if (ending_) {
    return;
  }
  if (answer.GetIfBool().value_or(true)) {
    Record();
    return;
  }
  timer_.Start(FROM_HERE, kImagesPoll,
               base::BindOnce(&PageCapture::AskWhetherImagesLoaded,
                              base::Unretained(this)));
}

// --- The picture ---

void PageCapture::Record() {
  paint_preview::PaintPreviewBaseService::CaptureParams params;
  params.web_contents = web_contents();
  params.persistence = paint_preview::RecordingPersistence::kMemoryBuffer;
  recorder_.CapturePaintPreview(
      params,
      base::BindOnce(&PageCapture::OnRecorded, weak_factory_.GetWeakPtr()));
}

void PageCapture::OnRecorded(
    paint_preview::PaintPreviewBaseService::CaptureStatus status,
    std::unique_ptr<paint_preview::CaptureResult> recording) {
  if (ending_) {
    return;
  }
  if (status != paint_preview::PaintPreviewBaseService::CaptureStatus::kOk) {
    LOG(ERROR) << "Page capture: " << paint_preview::ToString(status);
    Fail();
    return;
  }
  give_up_.Reset();
  // Now, so that the page has drawn itself there by the time it's seen.
  hold_->ScrollBack();
  auto [map, proto] =
      paint_preview::RecordingMapFromCaptureResult(std::move(*recording));
  recording_ = paint_preview::mojom::PaintPreviewBeginCompositeRequest::New();
  recording_->recording_map = std::move(map);
  recording_->preview = mojo_base::ProtoWrapper(std::move(proto));
  compositor_service_ = paint_preview::StartCompositorService(
      base::BindOnce(&PageCapture::Fail, weak_factory_.GetWeakPtr()));
  compositor_ = compositor_service_->CreateCompositor(base::BindOnce(
      &PageCapture::OnCompositorStarted, weak_factory_.GetWeakPtr()));
}

void PageCapture::OnCompositorStarted() {
  if (ending_) {
    return;
  }
  compositor_->BeginMainFrameComposite(
      std::move(recording_),
      base::BindOnce(&PageCapture::OnComposited, weak_factory_.GetWeakPtr()));
}

void PageCapture::OnComposited(
    Compositor::BeginCompositeStatus status,
    paint_preview::mojom::PaintPreviewBeginCompositeResponsePtr response) {
  if (ending_) {
    return;
  }
  // A page without one of its frames is still worth having.
  const bool composited =
      status == Compositor::BeginCompositeStatus::kSuccess ||
      status == Compositor::BeginCompositeStatus::kPartialSuccess;
  const auto root = composited ? response->frames.find(response->root_frame_guid)
                               : response->frames.end();
  if (root == response->frames.end() || root->second->scroll_extents.IsEmpty()) {
    LOG(ERROR) << "Page capture: nothing to draw";
    Fail();
    return;
  }
  // The recording is in the screen's pixels.
  const gfx::Size page = root->second->scroll_extents;
  const double pixels = static_cast<double>(page.width()) * page.height();
  scale_ = static_cast<float>(std::min(1.0, std::sqrt(kMostPixels / pixels)));
  size_ = gfx::Size(std::max(1, static_cast<int>(page.width() * scale_)),
                    std::max(1, static_cast<int>(page.height() * scale_)));
  NextSlice(/*drawn=*/true);
}

void PageCapture::NextSlice(bool drawn) {
  if (ending_) {
    return;
  }
  give_up_.Reset();
  if (!drawn) {
    LOG(ERROR) << "Page capture: no room for " << size_.ToString();
    Fail();
    return;
  }
  if (next_row_ >= size_.height()) {
    content::RenderWidgetHostView* view =
        web_contents()->GetRenderWidgetHostView();
    const double pixels_per_point =
        (view ? view->GetDeviceScaleFactor() : 1) * scale_;
    background_->PostTaskAndReplyWithResult(
        FROM_HERE,
        base::BindOnce(&Picture::Write, picture_, file_, pixels_per_point),
        base::BindOnce(&PageCapture::OnWritten, weak_factory_.GetWeakPtr()));
    return;
  }
  compositor_->BitmapForMainFrame(
      gfx::Rect(0, next_row_, size_.width(),
                std::min(kSliceHeight, size_.height() - next_row_)),
      scale_, base::BindOnce(&PageCapture::OnSlice, weak_factory_.GetWeakPtr()));
}

void PageCapture::OnSlice(Compositor::BitmapStatus status,
                          const SkBitmap& slice) {
  if (ending_) {
    return;
  }
  if (status != Compositor::BitmapStatus::kSuccess || slice.empty()) {
    LOG(ERROR) << "Page capture: no pixels from row " << next_row_;
    Fail();
    return;
  }
  const int row = std::exchange(next_row_, next_row_ + slice.height());
  background_->PostTaskAndReplyWithResult(
      FROM_HERE, base::BindOnce(&Picture::Draw, picture_, size_, row, slice),
      base::BindOnce(&PageCapture::NextSlice, weak_factory_.GetWeakPtr()));
}

void PageCapture::OnWritten(bool written) {
  if (!written) {
    LOG(ERROR) << "Page capture: couldn't write the picture";
    Fail();
    return;
  }
  if (!ending_) {
    End(Result::kDone);
  }
}

// --- The end ---

void PageCapture::Fail() {
  if (ending_) {
    return;
  }
  ending_ = true;
  timer_.Stop();
  give_up_.Stop();
  if (!hold_->ScrollBack()) {
    End(Result::kFailed);
    return;
  }
  timer_.Start(FROM_HERE, kScrollBack,
               base::BindOnce(&PageCapture::End, base::Unretained(this),
                              Result::kFailed));
}

void PageCapture::End(Result result) {
  DoneCallback done = std::move(done_);
  // Deletes this.
  web_contents()->RemoveUserData(UserDataKey());
  std::move(done).Run(result);
}

void PageCapture::PrimaryPageChanged(content::Page& page) {
  // Whatever else it waits for, the page it was for is gone.
  End(Result::kFailed);
}

void PageCapture::DidFinishNavigation(content::NavigationHandle* navigation) {
  // Back or forward within the document, which shows another view of it. A page
  // that changes its own address, as a feed does while it's scrolled, stays.
  if (navigation->IsInPrimaryMainFrame() && navigation->HasCommitted() &&
      navigation->IsSameDocument() &&
      (navigation->GetPageTransition() & ui::PAGE_TRANSITION_FORWARD_BACK)) {
    // The page scrolls to where that view was.
    hold_->ForgetPlace();
    End(Result::kFailed);
  }
}

void PageCapture::PrimaryMainFrameRenderProcessGone(
    base::TerminationStatus status) {
  End(Result::kFailed);
}

void PageCapture::WebContentsDestroyed() {
  End(Result::kTabClosed);
}

WEB_CONTENTS_USER_DATA_KEY_IMPL(PageCapture);

}  // namespace clair
