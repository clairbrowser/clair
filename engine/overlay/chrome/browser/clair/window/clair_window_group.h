// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_WINDOW_GROUP_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_WINDOW_GROUP_H_

#include <string>
#include <vector>

#include "base/functional/callback.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/weak_ptr.h"
#include "components/tabs/public/tab_interface.h"

class ClairBrowserWindow;
class GURL;
class Profile;

// What the user sees as one window. One Chromium Browser has one profile, so a
// window that shows Spaces of several profiles is a group of browsers, at most
// one per profile, of which one is shown and the rest are ordered out. Each
// member keeps its own ClairBrowserWindow, ClairNativeWindow and ClairWindow.
// Switching to a Space of another profile swaps the members in place: the
// incoming one takes the group's frame, is shown and made key, and the outgoing
// one is ordered out, in one run-loop turn without window animation. In macOS
// full screen, the incoming member covers the full-screen one instead.
//
// A browser Chromium creates on its own starts a group of its own. Incognito,
// guest and blank windows are groups of one, which never switch.
//
// The groups also hold the windows session restore brings back until it has
// finished, then arrange them by the user's restore setting.
class ClairWindowGroup {
 public:
  ClairWindowGroup(const ClairWindowGroup&) = delete;
  ClairWindowGroup& operator=(const ClairWindowGroup&) = delete;

  // --- Membership ---
  // ClairBrowserWindow's constructor: joins the group that is creating it,
  // or starts a new one.
  static void Join(ClairBrowserWindow* window);
  // ClairBrowserWindow's destructor.
  static void Leave(ClairBrowserWindow* window);
  // The group of `window`, or null.
  static ClairWindowGroup* Of(const ClairBrowserWindow* window);
  // The regular groups, most recently active first.
  static std::vector<ClairWindowGroup*> RegularByActivation();
  // The most recently active regular group other than `except`, or null.
  static ClairWindowGroup* MostRecentlyActive(const ClairWindowGroup* except);

  // A lowercase UUID, which a group's tabs carry in the session.
  const std::string& id() const { return id_; }
  // The member the user sees.
  ClairBrowserWindow* shown() const { return shown_; }
  std::vector<ClairBrowserWindow*> members() const;
  // The member for the profile with `profile_id`, or null.
  ClairBrowserWindow* MemberFor(const std::string& profile_id) const;
  bool IsHidden(const ClairBrowserWindow* window) const {
    return window != shown_.get();
  }
  // Whether it shows the user's Spaces: not an incognito, guest or blank
  // window's.
  bool is_regular() const;
  // The Space the group shows: its shown member's.
  std::string shown_space() const;

  // --- Switching ---
  // Shows `space`, of any profile: the shown member shows it, or the group
  // swaps to its member for the Space's profile, created hidden if need be.
  // `then` runs with the member showing it, once it does, which may wait for
  // the profile to load; with null if it can't. With `tab`, a row of `space` or
  // a favorite of its profile, the member shows that tab.
  void ShowSpace(const std::string& space,
                 base::OnceCallback<void(ClairBrowserWindow*)> then = {},
                 tabs::TabHandle tab = tabs::TabHandle::Null());
  // Runs `done` with the member for `profile_id`, created hidden if the group
  // has none; with null when the profile can't be loaded.
  void EnsureMember(const std::string& profile_id,
                    base::OnceCallback<void(ClairBrowserWindow*)> done);
  // Makes `member`, already showing the Space it should, the shown one.
  // `previous_space` is the Space the group showed, for ClairUI's slide.
  void SwapTo(ClairBrowserWindow* member, const std::string& previous_space);
  // Chromium asked to see a hidden member (Show(), Activate()): the group
  // switches to it.
  void ShowMember(ClairBrowserWindow* member);
  // A member became key: the group is the most recently active.
  void Activated();
  // The shown member shows another Space: clair.windows follows it.
  void ShownSpaceChanged(ClairBrowserWindow* member);

  // Whether Clair opened the window at launch or by reopening the last one,
  // rather than the user or a link while Clair ran. Such a window falls back to
  // a Space's most recently active tab where it never showed one
  // (ClairBrowserWindow::TabToShowIn()).
  bool opened_at_launch() const { return opened_at_launch_; }
  // The Space the group shows changed profile: shows it in the member for its
  // profile, without that fallback, which would take the tab reopened in
  // another window. A window that showed a still of one of its tabs opens the
  // command bar, as when a still's tab closes.
  void ShowSpaceInNewProfile();

  // The member holding the full-screen NSWindow, or null.
  ClairBrowserWindow* fullscreen_owner() const;
  // Whether the group is in macOS full screen.
  bool IsFullscreen() const;
  // `member` entered or left macOS full screen.
  void FullscreenChanged(ClairBrowserWindow* member, bool entered);
  // `member` is about to close. If it's the full-screen owner under a cover,
  // the cover becomes the window, as it isn't covering anything any more.
  void OwnerClosing(ClairBrowserWindow* member);

  // --- Closing ---
  // The user closes the window: each member's tabs go to the most recently
  // active other group's member for that profile, created hidden if need be,
  // and the emptied members close. With no other group, every member closes
  // through Chromium's close flow, hidden ones first.
  //
  // The last regular window, outside a quit, first asks every member's pages,
  // hidden members first, and only once all have agreed commits the close: it
  // marks it and closes the members.
  void CloseByUser();
  // `member`'s close was cancelled, as by staying on a page that asked or
  // declining a warning: the group's close stops, and the members still
  // open stay.
  void CloseCancelled(ClairBrowserWindow* member);
  // Whether the group is closing through Chromium's close flow: a close it
  // started hasn't been cancelled (CloseCancelled()).
  bool IsClosing() const { return closing_; }
  // Whether the group is the last regular window, closing with every page
  // agreed: its Today tabs are kept for the window that opens next, and its
  // pins' tabs unloaded.
  bool IsLastWindowCloseCommitted() const { return closing_ && committed_; }
  // A hidden member whose tabs have all gone closes.
  void MaybeCloseEmptyHiddenMember(ClairBrowserWindow* member);

  // --- Opening ---
  // Opens `url` in a new foreground tab of `space`, or shows the Space with no
  // tab when it's empty: in the most recently active regular group, or a new
  // window. `then` runs with the member that opened it, or null.
  static void OpenInSpace(
      const std::string& space,
      const GURL& url,
      base::OnceCallback<void(ClairBrowserWindow*)> then = {});
  // The Space a new window of `profile` shows: the profile's Space shown
  // most recently in this run, or else its first; empty when it has none.
  static std::string SpaceForNewWindow(Profile* profile);
  // The Space of a profile shown most recently in this run, if any.
  static std::string LastShownSpaceOf(const std::string& profile_id);
  // That Space, or else the profile's first; empty when it has none.
  static std::string SpaceOfProfile(const std::string& profile_id);
  // `window` opened in a profile no Space uses. Its pages open in
  // clair.last_space instead, and it closes.
  static void HandOverToLastSpace(ClairBrowserWindow* window);

  // Opens a blank window, with no tab and the command bar open, on the profile
  // of the most recently active window, or on that of the Space last shown when
  // that window is incognito or guest, or there is none.
  static void OpenBlankWindow();
  // File > New Window from a blank window: a window on the Space last shown,
  // with no tab and the command bar open, or, with no regular window open, what
  // the last one kept.
  static void OpenNewWindow();
  // The same for a click on the Dock icon with a blank window open and no
  // regular one. Returns whether it was so.
  static bool OpenBesideBlankWindows();
  // The profile a page that comes with no window of its own opens in, as a link
  // from another app: `last_used`, unless a blank window is the most recently
  // active. Then it's that of the most recently active regular window, or, with
  // none open, of the Space last shown, if it's loaded.
  static Profile* ProfileForPage(Profile* last_used);
  // Moves every tab of the blank `window` to the top of `space`, in their
  // order, and closes it. The most recently active regular group, or a new
  // window, shows the Space on the tab `window` showed.
  static void MoveAllTabs(ClairBrowserWindow* window, const std::string& space);

  // --- Session restore ---
  // Whether `window`'s Show() waits for session restore to finish.
  static bool HoldsShow(ClairBrowserWindow* window);
  // Whether a Show() or Activate() of `window` is start-up's, which mustn't
  // switch its group away from the member the arrangement chose: `window`
  // was arranged, is hidden, and its group hasn't switched since. The first
  // such call, and any others in the same task, are absorbed; after it the
  // window is forgotten. Members the group makes itself aren't held.
  static bool TakeStartupShow(const ClairBrowserWindow* window);
  // Session restore activated `window`: it was the last active one.
  static void NoteRestoreActivation(ClairBrowserWindow* window);
  // Reads the restore setting and starts listening for session restore.
  // Called once, when ClairUI starts.
  static void Start();
  // Whether a launch brings back every window as it was: with the restore
  // setting on, or after Chromium's own relaunch, such as an update's.
  static bool RestoresEveryWindow();

  // --- Reopening ---
  // The Dock icon, File > New Window or Restore Last Closed Tab with no regular
  // window open: session restore brings back what the last window kept, which
  // the arrangement shows as a launch does. True when it did, or when a window
  // is already on its way; the caller then opens nothing.
  static bool ReopenLastWindow(Profile* profile);
  // For Restore Last Closed Tab with no regular window open: the same, unless a
  // blank window, or a tab in one, of any profile closed after the last regular
  // window did. That comes back first: here, or, false, by Chromium when it's
  // `profile`'s own.
  static bool RestoreLastWindow(Profile* profile);
  // Whether, with no regular window open, there is something for
  // RestoreLastWindow() to bring back.
  static bool CanReopenLastWindow();
  // The profile is gone, and what its last window kept with it.
  static void ProfileRemoved(const std::string& profile_id);

 private:
  explicit ClairWindowGroup(std::string id);
  ~ClairWindowGroup();

  // The most recently active window of any kind, or null.
  static ClairBrowserWindow* FrontWindow();
  // Opens a window of `profile` with no tab and the command bar open, blank, or
  // else on `space`.
  static void OpenEmptyWindow(Profile* profile,
                              bool blank,
                              const std::string& space);

  void Add(ClairBrowserWindow* window);
  void Remove(ClairBrowserWindow* window);
  // Moves `window` from its group into this one, hidden.
  void Adopt(ClairBrowserWindow* window);
  // `other` joins the group, hidden (at the shown member's frame with
  // `at_frame`), or, when the group has a member of its profile, hands its
  // tabs to it and closes.
  void TakeIn(ClairBrowserWindow* other, bool at_frame);
  // MoveAllTabs() into this group.
  void TakeAllTabs(ClairBrowserWindow* window, const std::string& space);
  // Renames the group, as to the tag its restored tabs carry.
  void SetID(std::string id);
  // The group `member`'s tabs belong to changed: the session's tags follow.
  static void GroupTagsChanged(ClairBrowserWindow* member);
  // Shows `member` over the full-screen owner, or takes the cover away.
  void Cover(ClairBrowserWindow* member);
  void Uncover();
  // A cover stops covering: window controls, corners and behaviour back.
  static void EndCovering(ClairBrowserWindow* cover);
  // Closes the next member through Chromium's close flow, hidden ones
  // first.
  void CloseNext();
  // Asks the next member's pages whether they may close, without closing any;
  // commits once all agreed.
  void AskNext();
  // A member's pages answered; `generation` names the close that asked.
  void MemberAnswered(int generation, bool proceed);
  // Every page agreed: the members close, each marked as it does.
  void CommitClose();
  // `member` is about to close as part of the committed close: its pins'
  // tabs are tagged to unload, and its profile listed, and kept loaded, when it
  // keeps tabs.
  void MarkClosingMember(ClairBrowserWindow* member);
  // The close stopped: the marks are taken back, the members that agreed
  // ask again next time, and the Space shown is the one last shown.
  void CancelClose();
  // A member left while the group closes: the close goes on.
  void ContinueClose();
  // Each profile in clair.reopen_profiles the group has no member for gets one,
  // whose creation restores the profile's kept tabs.
  void ReopenProfiles();

  static void SessionRestored(Profile* profile, int tab_count);
  static void ArrangeRestoredWindows();

  std::string id_;
  std::vector<raw_ptr<ClairBrowserWindow>> members_;
  raw_ptr<ClairBrowserWindow> shown_ = nullptr;
  // The member over the full-screen owner, or null.
  raw_ptr<ClairBrowserWindow> cover_ = nullptr;
  raw_ptr<ClairBrowserWindow> fullscreen_owner_ = nullptr;
  // Closing through Chromium's close flow, one member after another.
  bool closing_ = false;
  // Asking the members' pages, in `to_ask_`'s order, `asked_` last; then
  // committed.
  bool asking_ = false;
  bool committed_ = false;
  std::vector<base::WeakPtr<ClairBrowserWindow>> to_ask_;
  base::WeakPtr<ClairBrowserWindow> asked_;
  // Clair.reopen_profiles as the commit found it, put back if the close
  // stops after it.
  std::vector<std::string> reopen_before_commit_;
  // Each close the group starts, or stops, has its own number, so a late
  // answer to an earlier one is ignored.
  int close_generation_ = 0;
  bool opened_at_launch_ = false;
  // Handing its pages over; it takes no part any more.
  bool handing_over_ = false;
  // The members session restore arranged, until the group switches; a
  // hidden one absorbs start-up's first show (TakeStartupShow).
  std::vector<base::WeakPtr<ClairBrowserWindow>> holds_startup_show_;
  base::WeakPtrFactory<ClairWindowGroup> weak_factory_{this};
};

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_WINDOW_GROUP_H_
