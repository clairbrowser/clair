// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_SPLITS_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_SPLITS_H_

#include <map>
#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "base/functional/callback_forward.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/weak_ptr.h"
#include "chrome/browser/ui/tabs/tab_strip_model_observer.h"
#include "components/split_tabs/split_tab_id.h"
#include "components/tabs/public/tab_interface.h"
#include "ui/base/window_open_disposition.h"

class ClairBrowserWindow;
class GURL;
class TabStripModel;

namespace content {
class NavigationHandle;
class WebContents;
struct OpenURLParams;
}  // namespace content

// One native window's split view. A Clair split is a Chromium split of two
// adjacent tabs in the window's strip: its ID is the SplitTabId, its ratio the
// split's ratio, and its pane order the strip's order. The active tab is the
// focused pane. This makes, changes and ends splits, focuses the pane the user
// clicks in, opens Option+clicked links and keeps a pinned split's ratio and the
// pane focused last in its record.
class ClairSplits : public TabStripModelObserver {
 public:
  explicit ClairSplits(ClairBrowserWindow* window);
  ClairSplits(const ClairSplits&) = delete;
  ClairSplits& operator=(const ClairSplits&) = delete;
  ~ClairSplits() override;

  // --- Any tab of a native window ---
  // The other tab of `tab`'s split, or null outside a split.
  static tabs::TabInterface* PartnerOf(const tabs::TabInterface* tab);
  // The split's two tabs, leading pane first; empty outside a split.
  static std::vector<tabs::TabInterface*> PanesOf(const tabs::TabInterface* tab);
  // Whether `tab` is a split's leading pane.
  static bool IsLeading(const tabs::TabInterface* tab);
  // The leading pane's share of the width; 0.5 outside a split.
  static double RatioOf(const tabs::TabInterface* tab);
  // The pane of `tab`'s split the user looked at last, or the leading one of
  // two that count as looked at together, or `tab` outside a split (spec
  // "Selecting the split row"). Once a pinned or favorited split's pages are
  // closed, its record has it, and they open counting as looked at in that
  // order.
  static tabs::TabInterface* LastFocusedPane(tabs::TabInterface* tab);
  // Marks the focused pane, the active `tab` or its Peek's parent, as the one
  // looked at last, in a pinned split's record too, as its split is about to
  // leave the window or to end.
  static void MarkFocusedPane(tabs::TabInterface* tab);

  // --- This window's tabs ---
  // Makes a split of `tab` and `other`, `other` leading when `other_leading`,
  // with `ratio`. `focus`, one of them or null, becomes active. Both must be in
  // this window's strip, and neither a Peek or in a split. Returns whether it
  // made the split.
  bool Make(tabs::TabInterface* tab,
            tabs::TabInterface* other,
            bool other_leading,
            double ratio,
            tabs::TabInterface* focus);
  // A new tab page as the trailing, focused pane of `tab`'s split.
  void MakeWithNewTab(tabs::TabInterface* tab);
  // `tab`, or for a pinned tab's or favorite's page, a copy of it made here as
  // Duplicate makes one, in the background, the first Today tab of the shown
  // Space, whichever window holds the page. Null when it can't be copied.
  tabs::TabInterface* CopyOfPinned(tabs::TabInterface* tab);
  // A copy of `pin`'s page as CopyOfPinned() makes it, or a new background tab
  // at its pinned URL, first in Today, while it has none, which leaves it
  // closed. Null for an unknown pin or another profile's, and in an incognito
  // or guest window.
  tabs::TabInterface* CopyOfPin(const std::string& pin);
  // A copy CopyOfPinned() made joins the Space of `tab`, the Today tab it
  // splits with, if that's another, and its row goes right before or after
  // `tab`'s, so the split's two panes share one Today list.
  static void PlaceBeside(tabs::TabInterface* copy,
                          tabs::TabInterface* tab,
                          bool after);
  // Whether `tab` can be a pane of a new split once CopyOfPinned() has
  // passed it: a pinned tab's or favorite's page always, as a copy stands for
  // it, and any other tab of the window's rows that is neither a Peek nor in
  // a split.
  static bool CanSplit(const tabs::TabInterface* tab);
  // Copies of the pages of `tab`'s split as a new Today split, with its pane
  // order and ratio, unnamed, the row right below it, shown with the copy of
  // the pane focused last focused.
  void Duplicate(tabs::TabInterface* tab);
  // The same for the pinned or favorited split `split`, a page that isn't
  // open opening at its pinned URL, as the first row of Today.
  void DuplicatePinned(const std::string& split);
  // `replacement` takes `pane`'s place in its split, focused; `pane` leaves the
  // split with its page.
  void Replace(tabs::TabInterface* pane, tabs::TabInterface* replacement);
  // Move Left and Move Right: swaps the panes, the focused one staying
  // focused.
  void Swap(tabs::TabInterface* tab);
  // Separate Tabs: ends `tab`'s split, both tabs keeping their pages, and
  // shows the focused pane's tab alone.
  void Separate(tabs::TabInterface* tab);
  void SetRatio(tabs::TabInterface* tab, double ratio);

  // A link Option+clicked in `source`, a page of this window, which reached the
  // browser as kNewSplitView: in a split's pane it loads in the other pane, as a
  // new navigation, and focuses it; otherwise it opens in a new tab beside the
  // page, the trailing, focused pane of a split with it. In a Peek, the Peek
  // closes and the link opens so from its parent's page. Returns false when
  // `source` isn't this window's.
  bool OpenLink(content::WebContents* source,
                const content::OpenURLParams& params,
                base::OnceCallback<void(content::NavigationHandle&)>&
                    navigation_handle_callback,
                content::WebContents** result);
  // The same for a link with a target, whose contents Chromium made first;
  // they go when the link loads in the other pane or is a Peek's, and become
  // the new pane otherwise.
  bool OpenLink(content::WebContents* source,
                std::unique_ptr<content::WebContents>& new_contents,
                const GURL& target_url,
                content::WebContents** result);

  // TabStripModelObserver:
  void OnTabStripModelChanged(TabStripModel* model,
                              const TabStripModelChange& change,
                              const TabStripSelectionChange& selection) override;
  void OnTabWillBeRemoved(tabs::TabInterface* tab, int index) override;
  void OnSplitTabChanged(const SplitTabChange& change) override;
  void OnTabStripModelDestroyed(TabStripModel* model) override;

 private:
  class FocusWatcher;

  TabStripModel* strip() const { return model_; }
  int IndexOf(const tabs::TabInterface* tab) const;
  // Opens a link of `page`, neither a Peek's nor another window's, in the other
  // pane of its split, or in a new split with it, and shows it unless `focus` is
  // false.
  bool OpenBeside(tabs::TabInterface* page,
                  const content::OpenURLParams& params,
                  bool focus,
                  base::OnceCallback<void(content::NavigationHandle&)>&
                      navigation_handle_callback,
                  content::WebContents** result);
  // Closes `peek`, then opens a link of its page as if from its parent's: only
  // once its tab has closed, since its page may ask before it's left, and stay.
  void OpenBesideParent(tabs::TabInterface* peek,
                        const content::OpenURLParams& params,
                        base::OnceCallback<void(content::NavigationHandle&)>
                            navigation_handle_callback);
  // The page `contents` a link opened beside `source` becomes the trailing,
  // focused pane of a split with it.
  void SplitWithNewPage(tabs::TabInterface* source,
                        content::WebContents* contents,
                        bool focus = true);
  // A pane's page took keyboard focus, as from a click in it.
  void PaneFocused(content::WebContents* contents);
  void Watch(tabs::TabInterface* tab);
  void Unwatch(const tabs::TabInterface* tab);
  // A split Chromium made puts the tab that was active, the one the link
  // was clicked in, in the leading pane.
  void LeadWith(split_tabs::SplitTabId split, tabs::TabHandle leading);
  // A split Chromium made holding a pinned tab's or favorite's page: restored,
  // it ends, the page staying with its pin; otherwise a copy of the page takes
  // its pane.
  void LeaveOutPinnedPages(split_tabs::SplitTabId split, bool restored);
  // Whether `tab` is a pinned tab's or favorite's page outside a pinned or
  // favorited split with `partner`.
  static bool IsLonePinnedPage(const tabs::TabInterface* tab,
                               const tabs::TabInterface* partner);
  // `copies`, leading first, as a new Today split with `ratio` and `name`, the
  // row right below `above`'s, or the first of Today without it, the copy at
  // `focus_index` focused.
  void MakeDuplicate(const std::vector<tabs::TabInterface*>& copies,
                     double ratio,
                     const std::string& name,
                     size_t focus_index,
                     tabs::TabInterface* above);
  // Both panes of the shown split are visible, and a page leaving it isn't
  // unless the window shows it otherwise.
  void UpdateVisibility(const std::vector<tabs::TabInterface*>& panes);
  // A pinned or favorited split's ratio follows its open tabs'.
  void KeepPinnedRatio(split_tabs::SplitTabId split);
  void Changed(const std::vector<tabs::TabInterface*>& panes);
  void ActivateTab(tabs::TabInterface* tab);

  const raw_ptr<ClairBrowserWindow> window_;
  raw_ptr<TabStripModel> model_;
  std::map<tabs::TabHandle, std::unique_ptr<FocusWatcher>> watchers_;
  // While this changes splits itself.
  bool changing_ = false;
  base::WeakPtrFactory<ClairSplits> weak_factory_{this};
};

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_SPLITS_H_
