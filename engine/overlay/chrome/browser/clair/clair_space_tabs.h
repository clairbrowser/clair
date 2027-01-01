// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_SPACE_TABS_H_
#define CHROME_BROWSER_CLAIR_CLAIR_SPACE_TABS_H_

#import <Foundation/Foundation.h>

#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <vector>

#include "base/callback_list.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/weak_ptr.h"
#include "base/scoped_multi_source_observation.h"
#include "base/supports_user_data.h"
#include "base/time/time.h"
#include "chrome/browser/clair/clair_pin_store.h"
#include "chrome/browser/clair/clair_space_store.h"
#include "chrome/browser/ui/tabs/tab_strip_model_observer.h"
#include "components/infobars/core/infobar_manager.h"
#include "components/tabs/public/tab_interface.h"

#if !defined(__OBJC__)
#error "clair_space_tabs.h returns Objective-C snapshots; include it from .mm files"
#endif

#import "chrome/browser/clair/ClairHost.h"

class Browser;
class ClairBrowserWindow;
class ClairWindowGroup;
class SessionService;
class Profile;
class TabStripModel;

namespace content {
class WebContents;
}  // namespace content

// One per profile. It observes the tab strip of every native window of the
// profile and keeps, for each Space, an ordered list of tab handles across all
// of them. The order is Clair's: the tab strip's order no longer means anything
// to the user, except that a Peek directly follows its parent. Each tab carries
// its Space as WebContents user data, which moves with it between windows and
// comes back with it from a session.
//
// It also owns what ClairUI hears about tabs: their snapshots, and the
// Space lists and tab changes it pushes to the host's ClairSpacesObserver,
// coalesced to once per run-loop turn per Space and per tab.
//
// An off-the-record profile (incognito, guest) has no Spaces: all its tabs
// belong to one Space of its own, which isn't in ClairSpaceStore. A blank window
// has a Space of its own too, among its regular profile's lists, so a tab moves
// between it and a user's Space without changing profile.
//
// A tab showing a pin's page is bound to the pin. It carries the pin's ID in
// its tag and in the session, and is in no Space's list: a pinned tab is listed
// with its pin, in the pin's order, and a favorite's tab belongs to the
// profile. A bound tab's Peek is in no list either; it follows its parent. A
// tab's custom name rides in its tag, or in its pin's record while bound.
class ClairSpaceTabs : public base::SupportsUserData::Data,
                       public TabStripModelObserver,
                       public infobars::InfoBarManager::Observer,
                       public clair::ClairPinStore::Observer {
 public:
  // The lists of `profile`'s tabs, created on first use.
  static ClairSpaceTabs* ForProfile(Profile* profile);
  // The lists holding `contents`, or null.
  static ClairSpaceTabs* ForWebContents(content::WebContents* contents);
  // Every profile's lists.
  static std::vector<ClairSpaceTabs*> All();
  // Pushes every profile's pending changes now, before a window hears that
  // its active tab changed.
  static void FlushAll();

  // A restored tab's Space and its place in the Space's list, read from the
  // session before the tab joins a strip.
  static void SetRestoredTag(content::WebContents* contents,
                             const std::string& space,
                             std::optional<int> rank);
  // The window group a restored tab's window belonged to.
  static void SetRestoredWindowTag(content::WebContents* contents,
                                   const std::string& group);
  // The pin a restored tab was bound to and its custom name and icon, read from the
  // session before the tab joins a strip. A new tab opened for a pin carries
  // the pin the same way.
  static void SetRestoredPinTag(content::WebContents* contents,
                                const std::string& pin,
                                const clair::TabLook& look);
  // The tab's ID and sort key in the sidebar's records, from the session, from
  // another Mac or a backup, or from the tab it's reopened from.
  static void SetRecordTag(content::WebContents* contents,
                           const std::string& id,
                           const std::string& order);
  static std::string RecordIDOf(content::WebContents* contents);
  // `to` stands for `from` from now on, as one reopened from it in another
  // profile: it takes its ID and key.
  static void MoveRecordTag(content::WebContents* from,
                            content::WebContents* to);
  static void SetPendingPin(content::WebContents* contents,
                            const std::string& pin);
  // The name of the split a restored tab was a pane of, read from the session
  // before the tab joins a strip.
  static void SetRestoredSplitName(content::WebContents* contents,
                                   const std::string& name);
  static std::string WindowTag(content::WebContents* contents);
  // When `contents` was last in use, as Clair records it, or a null time. A
  // restored tab's comes from the session. Chromium's own last active time is
  // set when a tab is shown, not when it is hidden.
  static base::Time LastUsed(content::WebContents* contents);
  static void SetRestoredLastUsed(content::WebContents* contents,
                                  base::Time time);
  // The tags session restore and Reopen Closed Tab need to put `contents`
  // back: its Space, its index in the Space's list, its window's group, its
  // pin and its name. Empty for a tab with no Space, as an incognito one.
  static std::map<std::string, std::string> SessionTags(
      content::WebContents* contents);

  // A window's placeholder, the hidden new tab page that is its active tab
  // while it shows a still or no tab. It's in no Space and has no row or session
  // tags. MarkPlaceholder() runs before the tab joins a strip.
  static void MarkPlaceholder(content::WebContents* contents);
  static bool IsPlaceholder(content::WebContents* contents);
  // Whether the user clicked, touched or pressed a key in the page `contents`
  // shows in the last 5 seconds. Unlike Chromium's transient activation, which
  // lasts as long, going full screen or opening a window doesn't spend it.
  static bool HadRecentInteraction(content::WebContents* contents);
  // Whether `contents`, which hasn't joined a strip, was given a Space or a pin,
  // as a restored tab or one opened for a pin.
  static bool HasPlace(content::WebContents* contents);
  // A link opened in a new tab from `opener`, rather than at the top of its
  // Space's list. In the background, as with Cmd-click, it joins the list
  // after the opener and the tabs opened from it, and from those, that follow
  // it, as in Arc; at the top of the list, after those, when the opener isn't
  // in it. In the foreground, as a `target="_blank"` link, it joins directly
  // after the opener's row, or at the top when the opener isn't in the list.
  // Runs before the tab joins a strip.
  static void MarkOpenedFromLink(content::WebContents* contents,
                                 tabs::TabInterface* opener,
                                 bool in_background);

  explicit ClairSpaceTabs(Profile* profile);
  ClairSpaceTabs(const ClairSpaceTabs&) = delete;
  ClairSpaceTabs& operator=(const ClairSpaceTabs&) = delete;
  ~ClairSpaceTabs() override;

  Profile* profile() const { return profile_; }
  // Whether the profile is regular, neither incognito nor guest. Its windows show
  // the user's Spaces, but for blank ones: ClairBrowserWindow::ShowsSpaces() says
  // whether a window does, and IsUserSpace() whether a tab's list is one.
  bool is_regular() const { return private_space_.empty(); }
  // Whether `space`, one of the lists here, is a Space of the user's. The list of
  // a blank window, or an off-the-record profile's, isn't: its tabs can't be
  // pinned or moved to a Space, and don't close by themselves.
  bool IsUserSpace(const std::string& space) const {
    return is_regular() && !space.empty() && !IsBlankSpace(space);
  }
  // A new blank window's own Space, which is never in ClairSpaceStore, and
  // whether `space` is one. A restored window has another than it had.
  static std::string NewBlankSpace();
  static bool IsBlankSpace(std::string_view space);
  // An off-the-record profile's own Space; empty for a regular profile.
  const std::string& private_space() const { return private_space_; }

  // A native window of the profile opened or is closing.
  void AddBrowser(ClairBrowserWindow* window);
  void RemoveBrowser(ClairBrowserWindow* window);

  // The Space `contents` belongs to, or empty while it isn't listed: a Today
  // tab's, a bound pinned tab's pin's, or a Peek's parent's. A favorite's
  // tab, and its Peek, have none.
  std::string SpaceOf(content::WebContents* contents) const;
  std::string SpaceOf(const tabs::TabInterface* tab) const;
  // Whether `tab` has a row or follows one: a Today tab, a bound tab, or the
  // Peek of either.
  bool IsListed(const tabs::TabInterface* tab) const;

  // --- The sidebar's records (clair_sidebar_records.h) ---
  struct RecordRow {
    tabs::TabHandle tab;
    std::string id;
    std::string order;
  };
  // The Today tabs of `space` that have a record, in order: neither Peeks nor
  // unused new tab pages. Each gets an ID the first time, and a sort key where
  // the one it has no longer fits its place. `seen` holds the IDs taken so far,
  // so that a tab brought back twice isn't one item twice.
  std::vector<RecordRow> RecordRows(const std::string& space,
                                    std::set<std::string>& seen);
  // Puts the tabs of `space` in the order of their records' keys, each with its
  // Peek. One without a record keeps its place after the one before it.
  void SortByRecords(const std::string& space);
  // Binds the Today tab `tab` to `pin`, a pin of this profile without a tab.
  bool BindToPin(tabs::TabInterface* tab, const std::string& pin) {
    return Bind(tab, pin);
  }

  // --- Pins ---
  // The pin `tab` is bound to, or empty.
  std::string PinOf(const tabs::TabInterface* tab) const;
  // The tab bound to `pin` among the profile's, or null.
  tabs::TabInterface* BoundTab(std::string_view pin) const;
  // Whether `tab` is bound to a favorite.
  bool IsFavoriteTab(const tabs::TabInterface* tab) const;
  // The bound tabs of a Space's pinned tabs, its folders' included, in the
  // sidebar's order.
  std::vector<tabs::TabInterface*> PinnedTabsIn(const std::string& space) const;
  // The bound tabs of the profile's favorites, in their order.
  std::vector<tabs::TabInterface*> FavoriteTabs() const;
  // The tab's custom name and icon: its pin's while bound, or its own.
  clair::TabLook LookOf(const tabs::TabInterface* tab) const;
  std::string NameOf(const tabs::TabInterface* tab) const;
  // Sets a Today tab's name, or its pin's while bound.
  void SetName(tabs::TabInterface* tab, const std::string& name);
  // Sets a Today tab's custom icon, or its pin's while bound; an empty one
  // removes it.
  void SetIcon(tabs::TabInterface* tab, const std::string& icon);
  // Gives `copy`, a copy of a tab or a pin, the original's name and icon.
  void SetLookOfCopy(tabs::TabInterface* copy, const clair::TabLook& look);
  // The name of `tab`'s split, or empty outside one: a pinned or favorited
  // split's own, or else the one both its panes carry in their tags, which ride
  // in the session.
  std::string SplitNameOf(const tabs::TabInterface* tab) const;
  // Names `tab`'s split, or clears its name with an empty one.
  void SetSplitName(tabs::TabInterface* tab, const std::string& name);
  // Gives `tab` `name` as its split's, as a pinned split becomes a Today
  // split or a pane takes another's place; an empty name, as it leaves a
  // split, clears it.
  void KeepSplitName(tabs::TabInterface* tab, const std::string& name);
  // Makes the Today row `tab` a pin at `index` in `container`, keeping its
  // page, its Peek and its name. Returns the pin's ID, or empty.
  std::string PinTab(tabs::TabInterface* tab,
                     const clair::PinContainer& container,
                     size_t index);
  // Makes a split of the Today rows `lead` and `trail` a pinned or favorited
  // split at `index` in `container`, keeping their pages, Peeks, names and
  // ratio. Returns the split's ID, or empty.
  std::string PinSplit(tabs::TabInterface* lead,
                       tabs::TabInterface* trail,
                       const clair::PinContainer& container,
                       size_t index);
  // Makes the Today row `tab` a pin beside the pinned tab `pin`, as a pinned
  // split in its place, `tab` the leading pane when `leading`, keeping its
  // page, its Peek and its name. Returns whether it did; if not, nothing
  // changed.
  bool PinBeside(tabs::TabInterface* tab, const std::string& pin, bool leading);
  // The pin bound to `tab` is going: `tab`, with its Peek, joins `space`'s
  // Today list at `index`, keeping its name.
  void UnbindToToday(tabs::TabInterface* tab,
                     const std::string& space,
                     int index);
  // Whether `tab`'s page is at its pin's pinned URL.
  bool IsAtPinnedURL(const tabs::TabInterface* tab) const;
  // `tab` is new, not restored, imported or moved: its window is told once the
  // list that adds it has gone out (-[ClairWindow tabDidOpen:]).
  void TabOpened(tabs::TabInterface* tab);
  // A window shows `tab`, with its split's other pane and its Peek's parent: a
  // closed folder holding one of their pins lists it.
  void TabShown(tabs::TabInterface* tab);
  // Whether a closed folder lists `pin`, one of the profile's: as
  // -[ClairPin isListed].
  bool IsPinListed(const clair::Pin& pin) const;
  // The Peek of the bound `parent` was expanded into a tab: it joins the
  // top of the Today list of `space`.
  void PeekExpanded(tabs::TabInterface* peek, const std::string& space);
  // `tab` is about to close as it reopens in another profile, bound to its pin
  // there: it lets go of the pin, and stays in no list.
  void UnbindForReopen(tabs::TabInterface* tab);
  // The Space `tab` belongs to, or will once it's listed: a tab restored from
  // a session or moved from another window carries its Space before the
  // lists hear of it, and Chromium may make it active first. Empty for a new
  // tab, which joins the Space its window shows.
  std::string IntendedSpaceOf(tabs::TabInterface* tab) const;
  // A Space's tabs in its order, Peeks included; with `browser`, only those
  // the browser holds.
  std::vector<tabs::TabInterface*> TabsIn(const std::string& space) const;
  std::vector<tabs::TabInterface*> TabsIn(const std::string& space,
                                          const Browser* browser) const;
  // The Spaces that have tabs here, in no particular order.
  std::vector<std::string> SpacesWithTabs() const;

  // A tab's snapshot for ClairUI.
  id<ClairTab> Snapshot(content::WebContents* contents) const;
  NSArray<id<ClairTab>>* Snapshots(const std::string& space) const;
  // A pin's snapshot, with its bound tab and Peek if they're this profile's.
  id<ClairPin> PinSnapshot(const clair::Pin& pin) const;

  // Moves `tab`, with its Peek, to `index` in its Space's list: the tab
  // ends at `index` and its Peek right after it. Touches no strip.
  void MoveTab(tabs::TabInterface* tab, int index);
  // Moves `tab`, with its Peek, to right after `anchor` and its Peek, or to
  // right before `anchor`. Both are rows of the same Space.
  void MoveTabBeside(tabs::TabInterface* tab,
                     tabs::TabInterface* anchor,
                     bool after);
  // Moves `tab`, with its Peek, to the top of `space`'s list.
  void SetSpace(tabs::TabInterface* tab, const std::string& space);
  // Moves `rows`, each a tab or a split's row, to the top of `space`'s list, in
  // their order.
  void MoveToTop(const std::vector<tabs::TabInterface*>& rows,
                 const std::string& space);
  // Keeps the first `count` tabs of `space`'s list above those session restore
  // is still bringing back to it.
  void KeepFirst(const std::string& space, size_t count);
  // `peek`, right after `parent` in the strip, became its Peek; it joins the
  // parent's Space, right after it.
  void PeekLinked(tabs::TabInterface* parent, tabs::TabInterface* peek);
  // `space` was deleted; any tab still in it, as one whose leave-page
  // confirmation is up, joins `fallback`.
  void SpaceRemoved(const std::string& space, const std::string& fallback);

  // Between these, `tab` moves from one window's strip to another's and keeps
  // its Space and its place in it.
  void BeginMove(tabs::TabInterface* tab);
  void EndMove(tabs::TabInterface* tab);
  // The placeholder `tab`, in `model`, becomes an ordinary tab at the top
  // of the Space its window shows.
  void ListPlaceholder(TabStripModel* model, tabs::TabInterface* tab);

  // `contents`, one of the profile's tabs, is in use now, or stopped being in
  // use just now: records the time in its tag and, for a regular profile, in
  // its session.
  void MarkInUse(content::WebContents* contents);
  // The same with the time another Mac used it.
  void SetLastUsed(content::WebContents* contents, base::Time time);

  // What to push at the end of this run-loop turn.
  void ListChanged(const std::string& space);
  // Every list, as when its tabs' window changed group: their session tags
  // are written again.
  void AllListsChanged();
  void TabChanged(content::WebContents* contents);
  // `tab` joined or left a split, or its split changed: its snapshot, its list
  // and its pin's container are pushed again.
  void SplitChanged(tabs::TabInterface* tab);
  // Pushes now.
  void Flush();

  // --- The last window's close ---
  // Records in the session, on each tab of `window` bound to a pin or favorite
  // now (PinOf, not a removed pin's ID SessionPinOf keeps), whether the last
  // window's close unloads it: "1" once the close is committed, "0" when it is
  // taken back.
  void WriteUnloadTags(ClairBrowserWindow* window, bool unload);
  // Whether `window` holds a tab that comes back after the last window's
  // close: one that isn't a new tab page, a Peek, a placeholder or bound to
  // a pin or favorite.
  bool HoldsTabsToKeep(ClairBrowserWindow* window) const;

  // TabStripModelObserver:
  void OnTabStripModelChanged(TabStripModel* model,
                              const TabStripModelChange& change,
                              const TabStripSelectionChange& selection) override;
  void OnTabChangedAt(tabs::TabInterface* tab,
                      TabChangeType change_type) override;
  void OnTabStripModelDestroyed(TabStripModel* model) override;

  // clair::ClairPinStore::Observer:
  void OnPinsChanged(const clair::PinContainer& container) override;

  // infobars::InfoBarManager::Observer:
  void OnInfoBarAdded(infobars::InfoBar* infobar) override;
  void OnInfoBarRemoved(infobars::InfoBar* infobar, bool animate) override;
  void OnInfoBarReplaced(infobars::InfoBar* old_infobar,
                         infobars::InfoBar* new_infobar) override;
  void OnManagerWillBeDestroyed(infobars::InfoBarManager* manager) override;

 private:
  class ProgressObserver;

  // Lists `tab`, just inserted at `index` in `model`.
  void Insert(TabStripModel* model, tabs::TabInterface* tab, int index);
  // Takes `tab` out of its list, and unbinds it; returns its Space, or empty.
  std::string Remove(const tabs::TabInterface* tab);
  // Binds `tab`, with its Peek, to `pin`, taking them out of any list. Returns
  // whether it did: a pin that isn't this profile's, or has a tab, stays as it
  // is.
  bool Bind(tabs::TabInterface* tab, const std::string& pin);
  // The bound tab's pin changed: its row and snapshot are pushed again, and
  // its title and icon follow its page while it's at the pinned URL.
  void BoundTabUpdated(content::WebContents* contents);
  void BoundFaviconUpdated(content::WebContents* contents, NSImage* icon);
  // Pushes the pins of `tab`'s container.
  void BoundChanged(const tabs::TabInterface* tab);
  // The pin the session records for `tab`: the one it's bound to, or the
  // one it was bound to before Remove Pin while that can come back.
  std::string SessionPinOf(const tabs::TabInterface* tab) const;
  // Takes `tab` out of its Space's list, leaving it bound; returns the Space.
  std::string RemoveFromLists(const tabs::TabInterface* tab);
  // Whether the page of `tab`, a bound tab, or of its Peek plays sound or uses
  // the camera or the microphone.
  bool RowPlaysOrRecords(tabs::TabInterface* tab) const;
  // Forgets that the profile's bound tabs were shown, except those a window
  // shows now.
  void KeepOnlyShownListed();
  // Forgets `tab`'s binding. `keep_tag` keeps the pin in its tag, for
  // Restore Last Closed Tab.
  void Unbind(const tabs::TabInterface* tab, bool keep_tag);
  // Puts `tab`, with its Peek, in `space`'s Today list at `index`.
  void ListInToday(tabs::TabInterface* tab, const std::string& space, int index);
  // The Space a tab whose pin went joins: its own if it still exists, its
  // window's, or else OwnSpace().
  std::string FallbackSpaceFor(tabs::TabInterface* tab) const;
  // Whether `space` exists and uses this profile.
  bool IsOwnSpace(const std::string& space) const;
  // The Space of this profile a tab with none joins: the one a new window of
  // the profile shows, or clair.last_space while the profile has none.
  std::string OwnSpace() const;
  // `tab` and its Peek, if it has one in the same window.
  std::vector<tabs::TabInterface*> FamilyOf(tabs::TabInterface* tab) const;
  // Puts each split's tabs in `list` together, the leading pane's family first.
  void KeepSplitsTogether(std::vector<tabs::TabHandle>& list);
  // Takes `tab`'s family out of `list` and returns its handles, in order.
  std::vector<tabs::TabHandle> TakeFamily(std::vector<tabs::TabHandle>& list,
                                          tabs::TabInterface* tab) const;
  // The window holding `model`, or null.
  ClairBrowserWindow* WindowFor(const TabStripModel* model) const;

  // Watches a tab's infobars and load progress.
  void Watch(content::WebContents* contents);
  void Unwatch(content::WebContents* contents);
  void InfobarChanged(infobars::InfoBar* infobar);

  // Records each tab's Space and index in the session where they changed.
  void WriteSessionTags(const std::string& space);
  // Session restore has created every window of `profile`; the restored
  // ranks have done their work.
  void SessionRestored(Profile* profile, int tab_count);
  // Records `tab`'s tags in the session if they changed; `rank` is its index
  // in its Today list, or -1 for a bound tab.
  void WriteTabTags(tabs::TabInterface* tab,
                    SessionService* service,
                    const std::string& space,
                    int rank);
  void PostFlush();

  const raw_ptr<Profile> profile_;
  std::string private_space_;
  std::map<std::string, std::vector<tabs::TabHandle>> lists_;
  // Each bound pin's tab.
  std::map<std::string, tabs::TabHandle> bound_;
  // The pins whose page plays or records, as last pushed.
  std::set<std::string> playing_;
  // Bound tabs whose session tags may have changed.
  std::set<tabs::TabHandle> changed_bound_;
  std::vector<raw_ptr<ClairBrowserWindow>> windows_;
  // Tabs moving between windows (BeginMove).
  std::set<tabs::TabHandle> moving_;
  std::set<std::string> changed_spaces_;
  std::set<int32_t> changed_tabs_;
  // New tabs their windows haven't been told of (-[ClairWindow tabDidOpen:]).
  std::vector<tabs::TabHandle> opened_tabs_;
  bool flush_posted_ = false;
  base::CallbackListSubscription session_restored_subscription_;
  base::ScopedMultiSourceObservation<infobars::InfoBarManager,
                                     infobars::InfoBarManager::Observer>
      infobar_observations_{this};
  std::vector<std::unique_ptr<ProgressObserver>> progress_observers_;
  base::WeakPtrFactory<ClairSpaceTabs> weak_factory_{this};
};

namespace infobars {
class InfoBar;
}  // namespace infobars

namespace clair {

// The IDs ClairUI knows a tab and an infobar by: what a snapshot carries and
// what the bridge resolves.
ClairTabID TabIDOf(content::WebContents* contents);
NSInteger InfobarIDOf(const infobars::InfoBar* infobar);
// Whether `contents` plays sound or uses the camera, microphone or screen
// capture.
bool IsPlayingOrCapturing(content::WebContents* contents);

// The host's Space calls, for clair_native_layer.mm. They keep the store, the
// lists and the windows in step.

// Starts telling `observer` what changes; kept weakly.
void AddSpacesObserver(id<ClairSpacesObserver> observer);
// Every Space, as snapshots, in order.
NSArray<id<ClairSpace>>* SpaceSnapshots();
// A Space's tabs in every profile, or an off-the-record profile's own Space's.
NSArray<id<ClairTab>>* TabsInSpace(const std::string& space);
// Pushes a Space's tab list to the observers.
void NotifyTabsInSpace(const std::string& space);
// Pushes one tab's snapshot to the observers.
void NotifyTab(id<ClairTab> tab);
// Tells the observers that a frame of `contents`' page asked for protected
// media, with the tab's snapshot. Does nothing for one that isn't a tab
// ClairUI knows.
void NotifyProtectedMediaRequest(content::WebContents* contents);
// Tells the observers that a record of the sidebar may have changed.
void NotifySidebarRecords();
// Pushes the profiles to the observers.
void NotifyProfiles(NSArray<id<ClairProfile>>* profiles);
// Tells the observers that the filter lists or the excluded sites changed.
void NotifyContentBlocking();
// (spaces spec, "Deleting a Space")
void DeleteSpace(const std::string& space);
// Within a profile the tab keeps its page; to a Space of another profile it
// reopens there. Either way a window whose active tab it was shows the Space.
void MoveTabToSpace(tabs::TabInterface* tab, const std::string& space);
// Reopens every tab of the blank `window` at the top of `space`, of another
// profile, in `group`'s member for it, and closes the window. The tab the window
// showed becomes active there.
void ReopenAllTabs(ClairBrowserWindow* window,
                   const std::string& space,
                   base::WeakPtr<ClairWindowGroup> group);
// Removes `space`, as another Mac did. What is left in it, pinned or not, moves
// to the first other Space, and each window showing it shows the Space before
// it. It goes once those do, which may take a profile's loading. Does nothing
// for the only Space.
void RemoveSpaceKeepingItems(const std::string& space);
// Makes `space` use `profile` and reopens its tabs there.
void SetSpaceProfile(const std::string& space, const std::string& profile);
// When the last-used profile has no Space, the profile of clair.last_space
// becomes the last-used one.
void KeepLastUsedProfileOnASpace();

// --- Pins ---
// The tab bound to `pin`, in any profile, or null.
tabs::TabInterface* BoundTabOf(std::string_view pin);
// A container's pins, as snapshots, in order.
NSArray<id<ClairPin>>* PinSnapshots(const PinContainer& container);
// A Space's pinned items, pins, splits and folders, as snapshots, in order.
NSArray<id<ClairPinnedItem>>* PinnedItemSnapshots(const std::string& space);
// A profile's favorites and favorited splits, in order.
NSArray<id<ClairPinnedItem>>* FavoriteItemSnapshots(const std::string& profile);
// Pushes a container's pins to the observers at the end of this run-loop
// turn, or with the next FlushAll().
void PinsChanged(const PinContainer& container);
// The host's pin calls. `folder` is a folder of the tab's Space, or empty.
void PinTab(tabs::TabInterface* tab,
            const std::string& folder,
            size_t index,
            bool favorite);
// The tabs of `pin`'s pinned split, once both are open in one window, become a
// Chromium split with its ratio.
void JoinPinnedSplit(const std::string& pin);
// Separate Tabs on a pinned or favorited split: its pins take its place, and
// a split of their open tabs ends.
void SeparatePinnedSplit(const std::string& split);
void MovePin(const std::string& pin, const PinContainer& to, size_t index);
// Writes the records through ClairPinStore::ApplyRecords, and has the tabs bound
// to them follow. A Today tab with a new pin's ID binds to it.
void ApplyPinRecords(std::vector<Folder> folders,
                     std::vector<PinnedSplit> splits,
                     std::vector<Pin> pins);
// The host's folder calls that reach tabs.
void SetFolderOpen(const std::string& folder, bool open);
void MoveFolder(const std::string& folder,
                const PinContainer& to,
                size_t index);
void DuplicateFolder(const std::string& folder);
void DeleteFolder(const std::string& folder);
void CloseTabsInFolder(const std::string& folder);
// Returns the new Space's ID, or empty.
std::string TurnFolderIntoSpace(const std::string& folder);
void RemovePin(const std::string& pin);
void ReturnToPinnedURL(const std::string& pin);
void ReplacePinnedURLWithCurrent(const std::string& pin);
void SetPinnedURL(const std::string& pin, const GURL& url);
void SetPinName(const std::string& pin, const std::string& name);
void SetPinIcon(const std::string& pin, const std::string& icon);
// The browser's pin calls, for `window`.
void OpenPin(ClairBrowserWindow* window, const std::string& pin);
void Unpin(ClairBrowserWindow* window, const std::string& pin, int index);
// Makes a pinned split of the pinned tab `pin` and the Today tab `tab` in the
// pinned tab's place, `tab` leading when `tab_leading`, and shows it in
// `window` with `tab` focused, the pinned tab's page opening if it isn't.
// Returns false, with nothing changed, when they can't be one.
bool SplitPinWithTab(ClairBrowserWindow* window,
                     const std::string& pin,
                     tabs::TabInterface* tab,
                     bool tab_leading);
// Restore Last Closed Tab in `window`: puts back the pin removed last, if
// that's newer than the newest entry Chromium would restore. Returns whether
// it did.
bool RestoreRemovedPin(ClairBrowserWindow* window);
// Whether `window` has a removed pin to put back.
bool HasRemovedPin(ClairBrowserWindow* window);
// Restore Last Closed Tab in `window`, which may show a Space of another
// profile than the tab or pin closed last: restores in the group's member whose
// profile closed something last, which the group then shows. Returns false when
// Chromium's own command should run in `window`.
bool RestoreLastClosed(ClairBrowserWindow* window);
// Whether Restore Last Closed Tab has anything to bring back in `window`'s
// group.
bool CanRestoreLastClosed(ClairBrowserWindow* window);
// Whether `url` is on another site than `current`: another scheme or host.
bool IsOtherSite(const GURL& url, const GURL& current);
// Whether a URL the user enters to open in `window`'s current tab opens in a
// new Today tab instead: the tab is a favorite's, not in a split, and `url` is
// on another site.
bool LeavesFavorite(ClairBrowserWindow* window, const GURL& url);
// Every window's title follows its active tab's name.
void UpdateWindowTitles();

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_SPACE_TABS_H_
