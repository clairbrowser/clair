// Copyright 2026 The Clair Authors
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0. If a copy of the MPL was not distributed with this file, You can
// obtain one at https://mozilla.org/MPL/2.0/.
//
// Adapted in part from Crest's CrestBrowserWindow (pauljoda/Crest, MPL-2.0),
// which adapts Mori's (MIT), and from Chromium's own
// WebUIBrowserWindow (BSD-3-Clause).

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BROWSER_WINDOW_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BROWSER_WINDOW_H_

#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "base/callback_list.h"
#include "base/functional/callback.h"
#include "base/functional/function_ref.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/weak_ptr.h"
#include "base/observer_list.h"
#include "base/time/time.h"
#include "base/timer/timer.h"
#include "chrome/browser/ui/browser_window.h"
#include "chrome/browser/ui/bubble_anchor_util.h"
#include "chrome/browser/ui/exclusive_access/exclusive_access_context.h"
#include "chrome/browser/ui/find_bar/find_bar.h"
#include "chrome/browser/ui/location_bar/location_bar.h"
#include "chrome/browser/ui/status_bubble.h"
#include "components/tabs/public/tab_interface.h"
#include "components/web_modal/web_contents_modal_dialog_host.h"
#include "ui/base/mojom/window_show_state.mojom.h"
#include "ui/gfx/geometry/rect.h"
#include "ui/gfx/geometry/size_f.h"
#include "ui/gfx/range/range.h"

#if !defined(__OBJC__)
#error "clair_browser_window.h holds Objective-C members; include it from .mm files"
#endif

@class ClairChromiumBrowser;
@class ClairNativeWindow;
@class NSEvent;
@class NSImage;
@class NSWindow;
@protocol ClairWindow;

class Browser;
class ClairBrowserWindow;
class ClairDownloads;
class SkBitmap;
class ClairExtensions;
class ClairPeeks;
class ClairSpaceTabs;
class ClairSplits;
class GURL;

namespace autofill {
class AutofillBubbleHandler;
}  // namespace autofill

namespace clair {
struct Pin;
struct PinContainer;
}  // namespace clair

// The location bar a native window gives Chromium: there is none to draw, but
// Chromium dereferences it on every tab switch. Focusing it opens the command
// bar. It has no chip controller, so permission requests use the bubble.
class ClairLocationBar : public LocationBar {
 public:
  explicit ClairLocationBar(ClairBrowserWindow* window);
  ~ClairLocationBar() override;

  // LocationBar:
  void FocusLocation(bool is_user_initiated, bool clear_focus_if_failed) override;
  void FocusSearch() override;
  void AnnounceAlert(const std::u16string& announcement) override;
  void UpdateFocusBehavior(bool toolbar_visible) override;
  void UpdateContentSettingsIcons() override;
  void SaveStateToContents(content::WebContents* contents) override;
  void Revert() override;
  OmniboxView* GetOmniboxView() override;
  OmniboxPopupView* GetOmniboxPopupView() override;
  OmniboxController* GetOmniboxController() override;
  bool ShouldCloseOmniboxPopup(ui::MouseEvent* event) override;
  content::WebContents* GetWebContents() override;
  LocationBarModel* GetLocationBarModel() override;
  std::optional<bubble_anchor_util::AnchorConfiguration> GetChipAnchor() override;
  ChipController* GetChipController() override;
  void OnChanged() override;
  void UpdateWithoutTabRestore() override;
  ui::TrackedElement* GetAnchorOrNull() override;
  BrowserWindowInterface* GetBrowser() override;
  Profile* GetProfile() override;
  bool IsInitialized() const override;
  bool IsVisible() const override;
  bool IsDrawn() const override;
  bool IsFullscreen() const override;
  bool IsEditingOrEmpty() const override;
  bool IsMouseHovered() const override;
  bool IsFocusWithin() const override;
  void InvalidateLayout() override;
  gfx::Rect Bounds() const override;
  gfx::Rect BoundsInScreen() const override;
  gfx::Size MinimumSize() const override;
  gfx::Size PreferredSize() const override;
  void Update(content::WebContents* contents) override;
  void ResetTabState(content::WebContents* contents) override;
  bool HasSecurityStateChanged() override;
  LocationBarTesting* GetLocationBarForTesting() override;

 private:
  const raw_ptr<ClairBrowserWindow> window_;
};

// Chromium's find bar for a native window (D8). The find field is ClairUI's;
// this keeps the text and reports results to it.
class ClairFindBar : public FindBar {
 public:
  explicit ClairFindBar(ClairBrowserWindow* window);
  ~ClairFindBar() override;

  // FindBar:
  FindBarController* GetFindBarController() const override;
  void SetFindBarController(FindBarController* find_bar_controller) override;
  void Show(bool animate, bool focus) override;
  void Hide(bool animate) override;
  void SetFocusAndSelection() override;
  void ClearResults(const find_in_page::FindNotificationDetails& results) override;
  void StopAnimation() override;
  void MoveWindowIfNecessary() override;
  void SetFindTextAndSelectedRange(const std::u16string& find_text,
                                   const gfx::Range& selected_range) override;
  std::u16string_view GetFindText() const override;
  gfx::Range GetSelectedRange() const override;
  bool IsMatchCase() const override;
  void SetMatchCase(bool match_case) override;
  void UpdateUIForFindResult(const find_in_page::FindNotificationDetails& result,
                             const std::u16string& find_text) override;
  void AudibleAlert() override;
  bool IsFindBarVisible() const override;
  void RestoreSavedFocus() override;
  bool HasGlobalFindPasteboard() const override;
  void UpdateFindBarForChangedWebContents() override;
  bool CanPopulateFromSelectedText() override;
  const FindBarTesting* GetFindBarTesting() const override;
  bool HasFocus() const override;
  void CloseOverlappingBubbles() override;
  views::Widget* GetHostWidget() override;

  // What the user typed in ClairUI's field: finds it, or the next match.
  void FindFromField(const std::u16string& text, bool forward);
  // Esc in ClairUI's field.
  void EndFromField();
  // The active tab is about to change: it remembers whether the field has the
  // keyboard (migrate-window-to-appkit D14).
  void ActiveTabWillChange();

 private:
  const raw_ptr<ClairBrowserWindow> window_;
  raw_ptr<FindBarController> controller_ = nullptr;
  std::u16string text_;
  gfx::Range selected_range_;
  // ClairUI's field has no match-case toggle, so this stays what the tab's
  // last search used, as FindBarController restores it.
  bool match_case_ = false;
  bool visible_ = false;
};

// Page full screen in a native window (D6). A page's request shows the page
// alone in macOS full screen; Chromium hears every full-screen transition of
// the window, whoever started it.
class ClairExclusiveAccessContext : public ExclusiveAccessContext {
 public:
  explicit ClairExclusiveAccessContext(ClairBrowserWindow* window);
  ~ClairExclusiveAccessContext() override;

  // ExclusiveAccessContext:
  Profile* GetProfile() override;
  bool IsFullscreen() const override;
  void EnterFullscreen(const url::Origin& origin,
                       ExclusiveAccessBubbleType bubble_type,
                       FullscreenTabParams fullscreen_tab_params) override;
  void ExitFullscreen() override;
  void UpdateExclusiveAccessBubble(
      const ExclusiveAccessBubbleParams& params,
      ExclusiveAccessBubbleHideCallback first_hide_callback) override;
  bool IsExclusiveAccessBubbleDisplayed() const override;
  void OnExclusiveAccessUserInput() override;
  content::WebContents* GetWebContentsForExclusiveAccess() override;
  bool CanUserEnterFullscreen() const override;
  bool CanUserExitFullscreen() const override;
  void UpdateUIForTabFullscreen() override;

  // The window finished entering or leaving macOS full screen.
  void WindowFullscreenChanged(bool entered);

  bool page_fullscreen() const { return page_fullscreen_; }

  // Esc arrived while the window was still animating into full screen, when
  // AppKit ignores a request to leave it; full screen ends once the window
  // is in. Returns whether the key was taken.
  bool DeferExitWhileEntering(NSEvent* event);

  // An Esc key-down in the window's own full screen, as Arc counts them
  // (arc-popup-notices D3): the first shows "esc again to exit fullscreen",
  // a second soon after leaves full screen. Returns whether it counted, so
  // the window doesn't leave full screen on it itself.
  bool CountEscapeTap(NSEvent* event);

 private:
  void SetPageFullscreen(bool fullscreen);
  void HideNotice(ExclusiveAccessBubbleHideReason reason);
  // Chromium's show time is up: its bubble would hide, the popup stays.
  void NoticeTimedOut();

  const raw_ptr<ClairBrowserWindow> window_;
  bool page_fullscreen_ = false;
  // Whether entering page full screen also entered macOS full screen, so
  // leaving it should leave macOS full screen too.
  bool entered_window_fullscreen_ = false;
  // Between asking the window for full screen and its getting there.
  bool entering_window_fullscreen_ = false;
  bool exit_when_entered_ = false;
  // The last Esc tap's event timestamp, or 0.
  NSTimeInterval last_escape_tap_ = 0;
  // Whether Chromium's bubble would show, which it asks.
  bool notice_visible_ = false;
  // Whether ClairUI may still show the notice, until the mode ends.
  bool notice_in_popup_ = false;
  ExclusiveAccessBubbleHideCallback notice_hide_callback_;
  base::OneShotTimer notice_timer_;
};

// Hosts Chromium's tab-modal dialogs (JavaScript dialogs, HTTP auth, print
// preview) over the card.
class ClairModalDialogHost : public web_modal::WebContentsModalDialogHost {
 public:
  explicit ClairModalDialogHost(ClairBrowserWindow* window);
  ~ClairModalDialogHost() override;

  // WebContentsModalDialogHost:
  gfx::NativeView GetHostView() const override;
  gfx::Point GetDialogPosition(const gfx::Size& size) override;
  gfx::Size GetMaximumDialogSize() override;
  void AddObserver(web_modal::ModalDialogHostObserver* observer) override;
  void RemoveObserver(web_modal::ModalDialogHostObserver* observer) override;

  // The card's size changed.
  void NotifyPositionRequiresUpdate() override;

 private:
  gfx::Rect CardRect() const;

  const raw_ptr<ClairBrowserWindow> window_;
  base::ObserverList<web_modal::ModalDialogHostObserver> observers_;
};

// Forwards link-hover URLs to the status capsule (D8).
class ClairStatusBubble : public StatusBubble {
 public:
  explicit ClairStatusBubble(ClairBrowserWindow* window);
  ~ClairStatusBubble() override;

  // StatusBubble:
  void SetStatus(const std::u16string& status) override;
  void SetURL(const GURL& url) override;
  void Hide() override;
  void MouseMoved(bool left_content) override;

  // add-split-view D13a: the link under the pointer in `source`, a page the
  // window shows, which may be a split's other pane.
  void SetURL(const GURL& url, content::WebContents* source);

 private:
  void Update();

  const raw_ptr<ClairBrowserWindow> window_;
  std::u16string status_;
  std::u16string url_;
  // The ClairTabID of the page the link is in, or -1 for the active one.
  int64_t url_tab_ = -1;
};

// share-tabs-across-windows D1, D2: how a window takes a tab another window
// holds.
struct ClairTakeOptions {
  ClairTakeOptions();
  ClairTakeOptions(ClairTakeOptions&&);
  ClairTakeOptions& operator=(ClairTakeOptions&&);
  ~ClairTakeOptions();

  // Whether the tab waits for its page's copy before it moves, when the
  // other window shows it; otherwise it moves at once, and the still's image
  // follows if the copy comes.
  bool wait_for_copy = true;
  // Clair's choice of the next tab, which sets no came-from (add-spaces D4).
  bool choosing = false;
  // Runs once the tab is active here, or at once when there's nothing to
  // take.
  base::OnceClosure then;
};

// Chromium's BrowserWindow for a native window (D1). Chromium keeps the
// browser, its tabs, session restore, commands and extensions; ClairUI draws
// the window.
//
// Each BrowserWindow method is one of:
// - forwarded to ClairUI (tabs, toolbar state, find, toasts, full screen);
// - answered from the NSWindow (bounds, state, activation);
// - handled in this overlay (the helpers above, DevTools, extensions,
//   downloads); or
// - one of D9's unavailable features, which does nothing and logs once.
class ClairBrowserWindow : public BrowserWindow {
 public:
  explicit ClairBrowserWindow(Browser* browser);
  ClairBrowserWindow(const ClairBrowserWindow&) = delete;
  ClairBrowserWindow& operator=(const ClairBrowserWindow&) = delete;
  ~ClairBrowserWindow() override;

  // The native window of `browser`, or null.
  static ClairBrowserWindow* FromBrowser(const BrowserWindowInterface* browser);
  // The native window showing `contents`, or null.
  static ClairBrowserWindow* FromWebContents(content::WebContents* contents);
  // Every native window.
  static std::vector<ClairBrowserWindow*> All();

  Browser* browser() const { return browser_; }
  base::WeakPtr<ClairBrowserWindow> GetWeakPtr() {
    return weak_factory_.GetWeakPtr();
  }

  ClairNativeWindow* ns_window() const { return ns_window_; }
  ClairChromiumBrowser* bridge() const { return bridge_; }
  // ClairUI's window; nil once the browser closed.
  id<ClairWindow> clair_window() const { return clair_window_; }

  ClairFindBar* find_bar() const { return find_bar_; }
  ClairExtensions* extensions() const { return extensions_.get(); }
  ClairDownloads* downloads() const { return downloads_.get(); }
  // The window's Peeks (add-peek design D1); null once the window is going.
  ClairPeeks* peeks() const { return peeks_.get(); }
  // The window's splits (add-split-view design D1); null once it's going.
  ClairSplits* splits() const { return splits_.get(); }
  // The tab lists of the window's profile (add-spaces design D2).
  ClairSpaceTabs* space_tabs() const { return space_tabs_; }

  // --- Spaces (add-spaces design D3, D4, D5; share-tabs-across-windows
  // design D1 to D4) ---
  // The Space the window shows. Its active tab always belongs to it, except
  // its placeholder while it shows a still.
  const std::string& shown_space() const { return shown_space_; }
  // Shows `space`: activates the tab last active in it here unless another
  // window shows it, or else the Space's most recently active row that no
  // window shows, taking it from the window that holds it, or else opens a
  // new tab page in it with the command bar. Ignored for an unknown Space and
  // in incognito and guest windows.
  // A Space of another profile is shown by the window's group, which swaps to
  // its member for that profile (add-profiles D3). With `again`, a member
  // the group swaps in shows the Space even if it showed it already, as its
  // active tab may be its placeholder.
  // With `tab`, a row of `space` or a favorite of its profile, the window
  // shows that tab instead (add-tab-switcher-and-tabs-menu D1).
  void ShowSpace(const std::string& space,
                 bool again = false,
                 tabs::TabInterface* tab = nullptr);
  // The tabs of the shown Space, in its order, whichever window of the
  // profile holds them: with Peeks, or only the rows the sidebar lists. An
  // incognito or guest window's are its own.
  std::vector<tabs::TabInterface*> SpaceTabs() const;
  // add-pinned-tabs-and-favorites D4: the rows of open tabs, its open pinned
  // tabs first; and its Today rows alone.
  std::vector<tabs::TabInterface*> Rows() const;
  // add-tab-folders D9: the pinned tabs of `space` that are rows here, open
  // or not, in the sidebar's order: a closed folder's only while it lists
  // them (nest-tab-folders D10). None in an incognito or guest window.
  std::vector<const clair::Pin*> RowPins(const std::string& space) const;
  // Adds those in `container`, which is under a closed folder if `closed`.
  void AddRowPins(const clair::PinContainer& container,
                  bool closed,
                  std::vector<const clair::Pin*>& pins) const;
  std::vector<tabs::TabInterface*> TodayRows() const;
  // A row the tab commands step through: an open tab, or a pinned tab that
  // isn't open, which landing on opens.
  struct TabCommandRow {
    raw_ptr<tabs::TabInterface> tab;
    std::string pin;
  };
  // The rows of the shown Space the tab commands act on, in the sidebar's
  // order (add-spaces D5): every pinned tab that is a row, open or not, a
  // pinned split once, and then the Today rows. Favorites are none.
  std::vector<TabCommandRow> TabCommandRows() const;
  // Whether `tab` is the row the window shows: the active tab, or the parent
  // of the active Peek. Never while the window shows a still.
  bool IsActiveRow(const tabs::TabInterface* tab) const;
  // The row the window shows or highlights: the active row, or the still's
  // tab; null when there's none.
  tabs::TabInterface* HighlightedRow() const;
  // refine-tab-close-and-launch D1: the tab to show once the active row `row`
  // leaves the Space, changing nothing: the tab the user came from, if it's
  // still listed or an open favorite; else, for a row, the row above, then
  // the row below, then the most recently active open favorite; for a
  // favorite's tab, the first row, then another open favorite. A close
  // another window started takes no tab another window shows. Null when
  // there's none.
  tabs::TabInterface* NextAfterClose(tabs::TabInterface* row) const;
  // D4: before the active row `row` leaves the Space, shows NextAfterClose(),
  // taking it from another window if need be. Returns false, changing
  // nothing, when there's none.
  // With `then`, a tab another window shows waits for its page's copy, and
  // `then` moves into the take and runs once the tab is here; without, the
  // tab moves at once.
  bool ShowNextRow(tabs::TabInterface* row, base::OnceClosure* then = nullptr);
  // D4: closes `tab`, in whichever window holds it, with its leave-page
  // confirmation, first showing the next tab if it's the active one. A page
  // with unload handlers is asked first, and the next tab shows once it
  // agrees.
  void CloseTab(tabs::TabInterface* tab);
  // refine-tab-close-and-launch D7: what comes before `tab`, which this
  // window holds, closes: the other pane of the shown split shows; or a page
  // that asks before leaving is marked, and the next tab waits for its
  // answer; or the next tab shows, or else a new tab page with the command
  // bar. The tab closes afterwards, by the caller.
  // With `then`, the user's close: the emptied Space's new tab page closes
  // the window instead, and `then` may move into the take of the next tab,
  // to run once it's here (see ShowNextRow()). Without, a close a page or an
  // extension started: the next tab is active on return, and the window
  // never closes. Returns false when the window closes in the tab's place.
  bool PrepareClose(tabs::TabInterface* tab, base::OnceClosure* then);
  // While Clair activates the next tab before a close.
  bool choosing_next() const { return choosing_next_; }
  // auto-close-unpinned-tabs D5: closes the rows named by `rows`, which this
  // window holds and doesn't show, and their Peeks, without asking their
  // pages; a split's two make one entry in the recently closed list. A row
  // it shows stays (refine-tab-close-and-launch D8).
  void CloseTabsAutomatically(const std::vector<tabs::TabHandle>& idle);
  // D4: `contents` answered a close. If Clair started it and the page agreed,
  // shows the next row before Chromium closes the tab.
  void BeforeUnloadFired(content::WebContents* contents, bool proceed);
  // Closes the rows below `tab` in its Space, from its Peek, in whichever
  // window holds each.
  void CloseTabsBelow(tabs::TabInterface* tab);
  // Activates `row`, or its Peek if it has one, taking it from another window
  // if need be.
  void ActivateRow(tabs::TabInterface* row,
                   ClairTakeOptions options = ClairTakeOptions());
  // Activates `tab` exactly, taking it from another window if need be.
  void ActivateTab(tabs::TabInterface* tab,
                   ClairTakeOptions options = ClairTakeOptions());
  // Opens a new tab page in the shown Space, optionally with the command bar.
  void OpenNewTabPage(bool show_command_bar);
  // Opens `url` in a new foreground tab of the shown Space, or a new tab page
  // with the command bar when it's empty.
  void OpenInShownSpace(const GURL& url);
  // Duplicate: a copy of `tab`, with its history, opened here as Chromium's
  // DuplicateTabAt() does, whichever window holds `tab`, active when
  // `active` and in the background otherwise. A pinned tab's or favorite's
  // copy is the first Today tab of the shown Space
  // (add-pinned-tabs-and-favorites D8); another window's tab's copy is the
  // row below it. Null when Chromium can't duplicate it.
  tabs::TabInterface* DuplicateTab(tabs::TabInterface* tab, bool active);
  // split-pins-by-copy D4: a new background tab at `url`, the first Today tab
  // of the shown Space.
  tabs::TabInterface* OpenBackgroundTab(const GURL& url);

  // --- Split view (add-split-view design D2, D8, D10 to D12) ---
  // The pages shown while `active` is the active tab: it, its Peek or
  // parent (add-peek D4), and its split's other pane (D5).
  std::set<content::WebContents*> PagesShownWith(
      content::WebContents* active) const;
  // Makes a split of `tab` and `other` here, `other` leading when
  // `other_leading` and focused, taking either from another window first.
  void SplitTabs(tabs::TabInterface* tab,
                 tabs::TabInterface* other,
                 bool other_leading);
  // A new tab page as the trailing, focused pane of `tab`'s split, here.
  void SplitWithNewTab(tabs::TabInterface* tab);
  // Shows `tab`'s split with the pane focused last, taking it from another
  // window if need be.
  void ShowSplit(tabs::TabInterface* tab);
  // D8: `replacement` takes `pane`'s place, focused.
  void ReplacePane(tabs::TabInterface* pane, tabs::TabInterface* replacement);
  // Separate Tabs, of a pinned or favorited split too (D10).
  void SeparateSplit(tabs::TabInterface* tab);
  // Closes both panes, each with its leave-page confirmation, first showing
  // the next row when the split is the active row. A pinned split keeps its
  // pins (Close and Keep Pinned).
  void CloseSplit(tabs::TabInterface* tab);
  // D10: shows a pinned or favorited split's open tabs as a split with
  // `ratio`, taking them from other windows if need be.
  void ShowPinnedSplit(tabs::TabInterface* lead,
                       tabs::TabInterface* trail,
                       double ratio);
  // D11: the Peek of `tab` becomes the trailing, focused pane of a split
  // with its parent.
  void OpenPeekInSplit(tabs::TabInterface* tab);

  // --- Window groups (add-profiles D3 to D6, D8, D13) ---
  // Whether the window is a member its group has ordered out.
  bool IsHiddenMember() const;
  // The group is about to swap this member in for `outgoing`, which shows
  // `previous_space`: ClairUI hears that Space as the one shown before, and
  // which window this one replaces (add-profiles D3, D12).
  void BeginSwapIn(const std::string& previous_space,
                   ClairBrowserWindow* outgoing);
  // Orders the window in above `above` (or front), makes it key when
  // `make_key`, and shows its pages.
  void Reveal(NSWindow* above, bool make_key);
  // The window comes in on the active macOS Space, whichever it was on when
  // ordered out, until the current task is done: ordering it in mustn't
  // switch macOS Spaces (add-profiles D3, D4).
  void JoinActiveSpace();
  // Hides its pages and, with `order_out`, orders the window out. A still it
  // showed ends, its placeholder staying active without one, and a take it
  // waits for is dropped (D5).
  void Conceal(bool order_out);
  // D4: the window covers its group's full-screen window: no corners or
  // window controls.
  void SetCovering(bool covering);
  // The window's NSWindow, or its group's full-screen one while it covers it,
  // which full-screen requests go to (D4).
  NSWindow* FullscreenNSWindow() const;
  // D5: moves every tab, the placeholder and `except` left out, to `target`,
  // a window of the same profile. Returns whether it moved any.
  bool HandTabsTo(ClairBrowserWindow* target, tabs::TabInterface* except);
  // Closes `tab` at once, without picking a next tab.
  void CloseTabWithoutChoosing(tabs::TabInterface* tab);
  // keep-today-tabs-on-last-window-close D1: whether the window is closing
  // for good: Chromium is closing its browser, or its group is closing. Its
  // Spaces are then shown without being written as the Space last shown or
  // the group's.
  bool IsClosingForGood() const;
  // D1: a close that stopped leaves the window on what it shows: it becomes
  // the Space last shown, when the window is key, and the group's.
  void SyncShownSpace();
  // Whether the window holds a tab other than its placeholder.
  bool HasRealTabs() const;
  // The URLs of its pages, new tab pages and the placeholder left out.
  std::vector<GURL> PageURLs() const;
  // D6: the group named by the first of its tabs restored with a group tag,
  // or empty.
  std::string RestoredGroupTag() const;
  // D6: shows `space` after session restore, on the restored selected tab
  // when it's in the Space or a favorite's; else on TabToShowAtLaunch(); else
  // on a new tab page with the command bar (refine-tab-close-and-launch D5).
  void ShowRestoredSpace(const std::string& space);
  // D6, D7: shows `space`, a Space of the window's profile, on a new tab of
  // `url`, or a new tab page when it's empty, with the command bar unless
  // `command_bar` is false.
  void ShowSpaceOnNewTab(const std::string& space,
                         const GURL& url,
                         bool command_bar = true);
  // D6: shows `space` at a launch that doesn't restore windows: on
  // TabToShowAtLaunch(), closing the new tab page Chromium opened if it's
  // here; or, without one, on a new tab page: the one Chromium already
  // opened in it, as it does when there was nothing to restore, or else a
  // new one, without the command bar (refine-tab-close-and-launch D5). A
  // page the launch was asked to open shows instead, in its Space. Returns
  // whether the caller should open the command bar: it opened a new tab page
  // in a Space that lists other tabs. On a new tab page the Space lists alone,
  // Chromium's or its own, ClairUI opens the command bar once the window is
  // key (replace-browser-window D18), and asking as well would close it
  // again (keep-today-tabs-on-last-window-close).
  bool ShowSpaceAtLaunch(const std::string& space);
  // When the active tab is a page the launch was asked to open, as a link
  // from another app, shows its Space, or `space` when it has none, and
  // returns true.
  bool ShowLaunchPage(const std::string& space);
  // Opens the command bar on the active tab once the window has shown, as a
  // window opened on a new tab page does.
  void OpenCommandBarWhenShown();
  // refine-tab-close-and-launch D10: a later profile's session restore gave
  // the window tabs. While it still shows the launch's new tab page, clean and
  // in the Space the launch showed, with nothing done in the command bar, the
  // tab TabToShowAtLaunch() finds shows in its place, and the page closes.
  void ShowTabRestoredAfterLaunch();
  // add-profiles D9: the active tab moved to another Space of the profile;
  // the window shows that Space, the tab staying active.
  void FollowActiveTab();
  // add-profiles D9: drops a take waiting for `tab`'s page copy.
  void DropPendingTakeOf(const tabs::TabInterface* tab);
  // add-tab-switcher-and-tabs-menu D1: shows `tab`, of any of the window's
  // Spaces or a favorite, as selecting its row or tile does, taking it from
  // another window if need be. Another profile's tab is shown by the window's
  // group, which swaps to its member for that profile.
  void ShowTab(tabs::TabInterface* tab);
  // D4: hands `done` a preview of `tab`'s page, `size` in points: the page as
  // it is now while a window shows it, else the copy kept when it was last
  // hidden, or nil.
  void RequestPreview(tabs::TabInterface* tab,
                      const gfx::SizeF& size,
                      base::OnceCallback<void(NSImage*)> done);
  // D5: runs a tab command over the rows of the shown Space. Returns whether
  // it ran; otherwise Chromium runs it.
  bool ExecuteTabCommand(int command);
  // add-space-shortcut-setting D7: whether `command` selects a tab by number
  // and the shown Space has that row, or any row for the last one. Such a key
  // runs before the page can take it.
  bool HasRowForTabCommand(int command) const;

  // --- Tabs shared across windows (share-tabs-across-windows D1, D2) ---
  // The window holding `tab`, or null.
  static ClairBrowserWindow* HolderOf(const tabs::TabInterface* tab);
  // When the user last looked at `row`, or at its Peek.
  static base::Time LastActiveTime(tabs::TabInterface* row);
  // Whether another window of the profile shows `row`.
  bool IsShownElsewhere(const tabs::TabInterface* row) const;
  // D1: moves `tab` and its Peek here from the window that holds them and
  // activates `tab`. The other window keeps a still if it showed them.
  void Take(tabs::TabInterface* tab,
            ClairTakeOptions options = ClairTakeOptions());
  // D2: the tab the window shows a still of, or a null handle.
  tabs::TabHandle still_tab() const { return still_tab_; }
  NSImage* still_image() const { return still_image_; }
  // D2: the still's tab closed: the placeholder becomes a new tab page of the
  // shown Space, with the command bar.
  void StillTabClosed();
  ClairExclusiveAccessContext* exclusive_access_context() {
    return &exclusive_access_context_;
  }
  ClairModalDialogHost* modal_dialog_host() { return &modal_dialog_host_; }

  // Events from the NSWindow.
  void WindowDidBecomeKey();
  void WindowDidResignKey();
  void WindowGeometryChanged();
  // Esc during page full screen, from the window rather than the page: it
  // ends full screen whatever has the keyboard, as in Chromium's window.
  // Returns whether the event was used.
  bool HandleExclusiveAccessKey(NSEvent* event);
  // An Esc nothing in the window used, from cancelOperation:. In the
  // window's own full screen it counts towards the double tap that leaves it
  // (arc-popup-notices D3); returns whether it did.
  bool CountEscapeTap(NSEvent* event);
  void WindowFullscreenChanged(bool entered);
  // The close button: Chromium's close flow, which may keep the window open.
  void WindowCloseRequested();

  // The find bar is going away with its FindBarController.
  void ForgetFindBar();

  // The active tab's docked DevTools changed (D5).
  void UpdateDevTools();

  // The link under the pointer in `source`, a page the window shows, or an
  // empty URL to hide the status (D8, add-split-view D13a).
  void SetStatusURL(const GURL& url, content::WebContents* source);

  // Shows a toast in the card (D8).
  void ShowToast(const std::u16string& text);

  // Where a bubble for the site controls attaches, in screen coordinates.
  gfx::Rect SiteControlsAnchorInScreen() const;

  // BrowserWindow / ui::BaseWindow:
  bool IsActive() const override;
  bool IsMaximized() const override;
  bool IsMinimized() const override;
  bool IsFullscreen() const override;
  gfx::NativeWindow GetNativeWindow() const override;
  gfx::Rect GetRestoredBounds() const override;
  ui::mojom::WindowShowState GetRestoredState() const override;
  gfx::Rect GetBounds() const override;
  void Show() override;
  void Hide() override;
  bool IsVisible() const override;
  void ShowInactive() override;
  void Close() override;
  void Activate() override;
  void Deactivate() override;
  void Maximize() override;
  void Minimize() override;
  void Restore() override;
  void SetBounds(const gfx::Rect& bounds) override;
  void FlashFrame(bool flash) override;
  ui::ZOrderLevel GetZOrderLevel() const override;
  void SetZOrderLevel(ui::ZOrderLevel order) override;
  bool IsOnCurrentWorkspace() const override;
  bool IsVisibleOnScreen() const override;
  void SetTopControlsShownRatio(content::WebContents* web_contents,
                                float ratio) override;
  bool DoBrowserControlsShrinkRendererSize(
      const content::WebContents* contents) const override;
  ui::NativeTheme* GetNativeTheme() override;
  const ui::ThemeProvider* GetThemeProvider() const override;
  const ui::ColorProvider* GetColorProvider() const override;
  int GetTopControlsHeight() const override;
  void SetTopControlsGestureScrollInProgress(bool in_progress) override;
  std::vector<StatusBubble*> GetStatusBubbles() override;
  void UpdateTitleBar() override;
  void UpdateLoadingAnimations(bool is_visible) override;
  void OnActiveTabChanged(content::WebContents* old_contents,
                          content::WebContents* new_contents,
                          int index,
                          int reason) override;
  void OnTabDetached(content::WebContents* contents, bool was_active) override;
  gfx::Size GetContentsSize() const override;
  void SetContentsSize(const gfx::Size& size) override;
  autofill::AutofillBubbleHandler* GetAutofillBubbleHandler() override;
  LocationBar* GetLocationBar() const override;
  ui::AcceleratorProvider* GetAcceleratorProvider() override;
  PinnedToolbarActions* GetPinnedToolbarActions() override;
  void SetFocusToLocationBar(bool is_user_initiated) override;
  void UpdateReloadStopState(bool is_loading, bool force) override;
  void UpdateToolbar(content::WebContents* contents) override;
  bool UpdateToolbarSecurityState() override;
  void UpdateCustomTabBarVisibility(bool visible, bool animate) override;
  void ResetToolbarTabState(content::WebContents* contents) override;
  void FocusToolbar() override;
  void ToolbarSizeChanged(bool is_animating) override;
  void TabDraggingStatusChanged(bool is_dragging) override;
  void LinkOpeningFromGesture(WindowOpenDisposition disposition) override;
  void FocusAppMenu() override;
  bool IsTabStripEditable() const override;
  void DisableTabStripEditingForTesting() override;
  bool IsToolbarVisible() const override;
  bool IsToolbarShowing() const override;
  bool IsLocationBarVisible() const override;
  void ShowUpdateChromeDialog() override;
  void ShowIntentPickerBubble(
      std::vector<apps::IntentPickerAppInfo> app_info,
      bool show_stay_in_chrome,
      bool show_remember_selection,
      apps::IntentPickerBubbleType bubble_type,
      const std::optional<url::Origin>& initiating_origin,
      IntentPickerResponse callback) override;
  void ShowBookmarkBubble(const GURL& url, bool already_bookmarked) override;
  ShowTranslateBubbleResult ShowTranslateBubble(
      content::WebContents* contents,
      translate::TranslateStep step,
      const std::string& source_language,
      const std::string& target_language,
      translate::TranslateErrors error_type,
      bool is_user_gesture) override;
  DownloadBubbleUIController* GetDownloadBubbleUIController() override;
  void ConfirmBrowserCloseWithPendingDownloads(
      int download_count,
      DownloadCloseType dialog_type,
      base::OnceCallback<void(bool)> callback) override;
  void ShowAppMenu() override;
  void PreHandleDragUpdate(const content::DropData& drop_data,
                           const gfx::PointF& point) override;
  void PreHandleDragExit() override;
  void HandleDragEnded() override;
  content::KeyboardEventProcessingResult PreHandleKeyboardEvent(
      const input::NativeWebKeyboardEvent& event) override;
  bool HandleKeyboardEvent(const input::NativeWebKeyboardEvent& event) override;
  std::unique_ptr<FindBar> CreateFindBar() override;
  web_modal::WebContentsModalDialogHost* GetWebContentsModalDialogHost()
      override;
  web_modal::WebContentsModalDialogHost* GetWebContentsModalDialogHostFor(
      content::WebContents* web_contents) override;
  void ShowAvatarBubbleFromAvatarButton(bool is_source_accelerator) override;
  void ShowHatsDialog(
      const std::string& site_id,
      const std::optional<std::string>& hats_histogram_name,
      const std::optional<uint64_t> hats_survey_ukm_id,
      base::OnceClosure success_callback,
      base::OnceClosure failure_callback,
      const SurveyBitsData& product_specific_bits_data,
      const SurveyStringData& product_specific_string_data) override;
  ExclusiveAccessContext* GetExclusiveAccessContext() override;
  std::string GetWorkspace() const override;
  bool IsVisibleOnAllWorkspaces() const override;
  void ShowEmojiPanel() override;
  std::unique_ptr<content::EyeDropper> OpenEyeDropper(
      content::RenderFrameHost* frame,
      content::EyeDropperListener* listener) override;
  void ShowCaretBrowsingDialog() override;
  void CreateTabSearchBubble() override;
  void CloseTabSearchBubble() override;
  void ShowIncognitoClearBrowsingDataDialog() override;
  void ShowIncognitoHistoryDisclaimerDialog() override;
  bool IsUnframedModeEnabled() const override;
  bool GetCanResize() override;
  ui::mojom::WindowShowState GetWindowShowState() const override;
  void ShowChromeLabs() override;
  BrowserView* AsBrowserView() override;

 protected:
  // BrowserWindow:
  void DeleteBrowserWindow() override;

 private:
  // The zoom of the active tab changed.
  void ZoomChanged(bool can_show_bubble);
  // Tells ClairUI the browser closed and lets go of it, once.
  void DetachFromClairUI();
  // D3: the window now shows `space`; ClairUI hears of it with the next push.
  void SetShownSpace(const std::string& space);
  // share-tabs-across-windows D3: the tab `space` shows when the window
  // switches to it, or null when it has no open tab that no other window
  // shows.
  tabs::TabInterface* TabToShowIn(const std::string& space);
  // refine-tab-close-and-launch D4: the tab a launch shows `space` on:
  // TabToShowIn(), unless it's a clean new tab page; else the Space's most
  // recently active row that isn't one; else the profile's most recently
  // active open favorite; none of them shown in another window. Null when
  // there's none, and a new tab page shows.
  tabs::TabInterface* TabToShowAtLaunch(const std::string& space);
  // The profile's most recently active open favorite for which `usable`
  // holds, or null.
  tabs::TabInterface* LatestFavorite(
      base::FunctionRef<bool(tabs::TabInterface*)> usable) const;
  // Closes `page`, a clean new tab page a launch left, once another tab shows
  // in its place, as no page the user opened (refine-tab-close-and-launch
  // D5). Does nothing while it's the active tab.
  void CloseLaunchPage(tabs::TabInterface* page);
  // D10: remembers the active tab as the launch's new tab page, when it's a
  // clean one in `space`, for ShowTabRestoredAfterLaunch().
  void NoteLaunchPage(const std::string& space);
  // Shows `target`, a tab TabToShowIn() picked.
  void ShowTabOfSpace(tabs::TabInterface* target);
  // share-tabs-across-windows D3: shows `row` as Clair's choice of the next
  // tab, which sets no came-from.
  // With `then`, as ShowNextRow().
  void ChooseRow(tabs::TabInterface* row, base::OnceClosure* then);
  // add-profiles D13: the active row `row` closes with no other row to show:
  // a new tab page with the command bar takes its place in the Space, or,
  // when `row` is itself a new tab page and the Space's only row, the window
  // closes as the user's close does. Returns whether the window closes.
  bool KeepEmptiedSpace(tabs::TabInterface* row);
  // D13, refine-tab-close-and-launch D3: whether `row` is a clean new tab
  // page that is the shown Space's only row, with no tab to show after it.
  bool IsEmptiedSpacePage(tabs::TabInterface* row) const;
  // refine-tab-close-and-launch D2: whether `tab` is an unpinned new tab page
  // with no history, which isn't loading another page.
  bool IsCleanNewTabPage(tabs::TabInterface* tab) const;
  // Closes `handle`'s tab, with its leave-page confirmation.
  void CloseTabNow(tabs::TabHandle handle);
  // D1: whether `tab` is one this window can take: another regular window's
  // of the same profile, and not a placeholder.
  bool CanTake(const tabs::TabInterface* tab) const;
  // D1, D2: moves the tab named by `handle` here once its page's copy has
  // come (empty without one), leaving a still in the window that showed it.
  // `generation` tells a take from one cancelled since.
  void FinishTake(tabs::TabHandle handle,
                  int generation,
                  ClairTakeOptions options,
                  const SkBitmap& copy);
  // D1: drops the take waiting for its page's copy, if any, and runs what
  // was to run after it.
  void CancelPendingTake();
  // D2: the copy of the still's page came after the tab left.
  void SetStillImage(tabs::TabHandle handle, const SkBitmap& copy);
  NSImage* StillImageFrom(const SkBitmap& copy) const;
  // add-tab-switcher-and-tabs-menu D4: before `old_contents` and the pages
  // shown with it are hidden, copies each one that stops being shown,
  // `shown` being the pages shown from now on, and keeps it as its preview.
  void KeepPreviews(content::WebContents* old_contents,
                    const std::set<content::WebContents*>& shown);
  // D2: copies `row`'s page, waiting at most 250 ms, and hands `done` the
  // copy, or an empty bitmap.
  void CopyPage(tabs::TabInterface* row,
                base::OnceCallback<void(const SkBitmap&)> done);
  // D1: moves `row` and its Peek from `from` to this window's strip, keeping
  // their place in the Space's list. Activates nothing.
  void MoveFamilyHere(ClairBrowserWindow* from, tabs::TabInterface* row);
  // D2: starts a still of `row`, which another window is taking, with its
  // page's copy (empty without one), and activates a placeholder.
  void BeginStill(tabs::TabInterface* row, const SkBitmap& copy);
  // D2: ends the still, closing the placeholder unless it became a tab.
  void EndStill();
  tabs::TabInterface* placeholder() const;
  // Brings `tab` here with its row, as a take does, then runs `then`.
  void BringHere(tabs::TabInterface* tab, base::OnceClosure then);
  // Closes the tabs named by `handles` together, each with its leave-page
  // confirmation; a split's two make one entry in the recently closed list.
  void CloseTabsNow(std::vector<tabs::TabHandle> handles);

  const raw_ptr<Browser> browser_;
  ClairNativeWindow* __strong ns_window_ = nil;
  ClairChromiumBrowser* __strong bridge_ = nil;
  id<ClairWindow> __strong clair_window_ = nil;
  ClairLocationBar location_bar_;
  ClairModalDialogHost modal_dialog_host_;
  ClairExclusiveAccessContext exclusive_access_context_;
  ClairStatusBubble status_bubble_;
  std::unique_ptr<autofill::AutofillBubbleHandler> autofill_bubble_handler_;
  std::unique_ptr<ClairExtensions> extensions_;
  std::unique_ptr<ClairDownloads> downloads_;
  std::unique_ptr<ClairPeeks> peeks_;
  std::unique_ptr<ClairSplits> splits_;
  // Owned by the profile.
  raw_ptr<ClairSpaceTabs> space_tabs_ = nullptr;
  // add-spaces D3: the Space the window shows, and the tab last active in
  // each Space here.
  std::string shown_space_;
  std::map<std::string, tabs::TabHandle> last_active_;
  // D4: the row the user selected the active tab from, or null.
  tabs::TabHandle came_from_;
  // While Clair activates the next tab before a close, which sets no
  // came-from.
  bool choosing_next_ = false;
  // share-tabs-across-windows D2: the tab the window shows a still of, its
  // page's copy and the placeholder under it.
  tabs::TabHandle still_tab_;
  NSImage* __strong still_image_ = nil;
  tabs::TabHandle placeholder_;
  // D1: the tab waiting for its page's copy before it moves here, what joined
  // that take, and a count that tells a take from one cancelled since.
  tabs::TabHandle taking_;
  std::vector<base::OnceClosure> pending_take_thens_;
  int take_generation_ = 0;
  // D3: while a close another window started chooses the next tab, which
  // takes none another window shows; and the same for a close waiting on its
  // page's answer.
  bool closing_for_another_window_ = false;
  bool pending_close_for_another_window_ = false;
  // D4: the active row Clair is closing, while its page is asked; or null.
  tabs::TabHandle pending_close_;
  // add-split-view D12: a pinned split's pane whose page is asked before it
  // closes, and its pin, which leaves the split only once the page agrees.
  tabs::TabHandle pending_split_close_;
  std::string pending_split_pin_;
  // Owned by the browser's FindBarController once created.
  raw_ptr<ClairFindBar> find_bar_ = nullptr;
  base::CallbackListSubscription zoom_subscription_;
  // The real Show(), once session restore has finished and the window is its
  // group's shown member.
  void ShowNow();
  // add-profiles D8: the regular window opened in a profile no Space uses.
  bool hands_over_ = false;
  // add-profiles D6: the command bar opens when the window next becomes key.
  bool command_bar_when_key_ = false;
  // D10: the new tab page ShowSpaceAtLaunch() left the window on, and its
  // Space, until a tab restored later shows in its place or the user moves on.
  tabs::TabHandle launch_page_;
  std::string launch_space_;
  // Whether Show() recorded the frame the window was created at.
  bool placement_recorded_ = false;
  // The show state session restore asked for, applied when first shown.
  ui::mojom::WindowShowState initial_show_state_ =
      ui::mojom::WindowShowState::kDefault;
  // The frame outside full screen, minimized and zoomed states.
  gfx::Rect restored_bounds_;
  bool detached_ = false;
  base::WeakPtrFactory<ClairBrowserWindow> weak_factory_{this};
};

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BROWSER_WINDOW_H_
