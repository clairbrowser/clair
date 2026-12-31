// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_window_group.h"

#import <AppKit/AppKit.h>

#include <algorithm>
#include <map>
#include <set>
#include <utility>

#include "base/auto_reset.h"
#include "base/check.h"
#include "base/functional/bind.h"
#include "base/no_destructor.h"
#include "base/task/sequenced_task_runner.h"
#include "base/time/time.h"
#include "base/timer/timer.h"
#include "base/uuid.h"
#include "chrome/browser/clair/clair_importer.h"
#include "chrome/browser/clair/clair_native_layer.h"
#include "chrome/browser/clair/clair_profiles.h"
#include "chrome/browser/clair/clair_space_store.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/clair/window/clair_blank_windows.h"
#import "chrome/browser/clair/window/clair_browser_bridge.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_extensions.h"
#import "chrome/browser/clair/window/clair_native_window.h"
#include "chrome/browser/lifetime/browser_shutdown.h"
#include "chrome/browser/profiles/keep_alive/profile_keep_alive_types.h"
#include "chrome/browser/profiles/keep_alive/scoped_profile_keep_alive.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/sessions/session_restore.h"
#include "chrome/browser/sessions/session_service.h"
#include "chrome/browser/sessions/session_service_factory.h"
#include "chrome/browser/sessions/tab_restore_service_factory.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "chrome/browser/ui/browser_window/public/create_browser_window.h"
#include "chrome/browser/ui/startup/startup_browser_creator.h"
#include "chrome/browser/ui/startup/startup_tab.h"
#include "chrome/browser/ui/unload_controller.h"
#include "components/sessions/core/tab_restore_service.h"
#include "components/sessions/core/tab_restore_types.h"
#include "url/gurl.h"

namespace {

// The user default ClairUI's Advanced page writes.
NSString* const kRestoreWindowsKey = @"ClairRestoreWindows";

// Every group, most recently active first.
std::vector<ClairWindowGroup*>& Groups() {
  static base::NoDestructor<std::vector<ClairWindowGroup*>> groups;
  return *groups;
}

std::map<const ClairBrowserWindow*, ClairWindowGroup*>& Membership() {
  static base::NoDestructor<std::map<const ClairBrowserWindow*, ClairWindowGroup*>>
      membership;
  return *membership;
}

// The group creating a member, which the new window joins.
ClairWindowGroup* g_joining = nullptr;

// The Space of each profile shown most recently in this run.
std::map<std::string, std::string>& LastShownSpaces() {
  static base::NoDestructor<std::map<std::string, std::string>> spaces;
  return *spaces;
}

// --- Session restore ---

// The user's setting, read once at launch, or true for a launch that follows
// Chromium's relaunch, such as an update's.
bool g_restore_windows = false;
// The windows session restore created, held until it has finished.
std::vector<base::WeakPtr<ClairBrowserWindow>>& Restored() {
  static base::NoDestructor<std::vector<base::WeakPtr<ClairBrowserWindow>>>
      restored;
  return *restored;
}
// The window session restore activated: the one last active.
base::WeakPtr<ClairBrowserWindow>& LastActivatedByRestore() {
  static base::NoDestructor<base::WeakPtr<ClairBrowserWindow>> window;
  return *window;
}
// Arranges the held windows should session restore never say it has
// finished. Each arrangement stops it; the next held window starts it again.
base::OneShotTimer& ArrangeFallback() {
  static base::NoDestructor<base::OneShotTimer> timer;
  return *timer;
}
// The group the first arrangement of this launch made, with restoring off:
// browsers a later profile's session restore brings join it.
base::WeakPtr<ClairWindowGroup>& RestoreGroup() {
  static base::NoDestructor<base::WeakPtr<ClairWindowGroup>> group;
  return *group;
}

// Keeps each profile loaded that the last window's close left with tabs that
// come back, until they have. Chromium unloads a profile with its last window. A
// blank window opened after that would start a new session file, holding only
// itself, and quitting then would lose the tabs in the old one.
std::map<std::string, std::unique_ptr<ScopedProfileKeepAlive>>& KeptLoaded() {
  static base::NoDestructor<
      std::map<std::string, std::unique_ptr<ScopedProfileKeepAlive>>>
      kept;
  return *kept;
}

// When the last regular window closed, or else when Clair started: what closed
// since closed in a blank window.
base::Time& LastRegularClose() {
  static base::Time time = base::Time::Now();
  return time;
}

// The profile of what a blank window closed last, itself or one of its tabs,
// since the last regular window closed. Null with nothing closed there since.
Profile* ClosedLastInBlankWindow() {
  Profile* owner = nullptr;
  base::Time newest = LastRegularClose();
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    sessions::TabRestoreService* service =
        lists->is_regular()
            ? TabRestoreServiceFactory::GetForProfile(lists->profile())
            : nullptr;
    if (!service || service->entries().empty()) {
      continue;
    }
    const sessions::tab_restore::Entry& entry = *service->entries().front();
    if (entry.timestamp > newest && clair::ClosedInBlankWindow(entry)) {
      newest = entry.timestamp;
      owner = lists->profile();
    }
  }
  return owner;
}

// `profile_id`'s kept tabs are back, or it had none.
void DoneReopening(const std::string& profile_id) {
  clair::ClairSpaceStore::Get()->TakeReopenProfile(profile_id);
  KeptLoaded().erase(profile_id);
}

bool IsRestored(const ClairBrowserWindow* window) {
  return std::ranges::any_of(Restored(), [window](const auto& weak) {
    return weak.get() == window;
  });
}

// Once a group's members are in place, a restored session's included, the Today
// tabs an import kept for the first window are written. After the current task,
// so a member being made is complete.
void ScheduleKeptToday() {
  if (!Restored().empty()) {
    // ArrangeRestoredWindows schedules it once session restore is done.
    return;
  }
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(&clair::WriteKeptTodayTabs));
}

// Whether a browser for `profile` may be created now; while onboarding shows,
// none may.
bool CanCreateBrowser(Profile& profile) {
  return GetBrowserWindowCreationStatusForProfile(profile) ==
         BrowserWindowInterface::CreationStatus::kOk;
}

std::string ProfileIDOf(const ClairBrowserWindow* window) {
  return window ? clair::ClairProfiles::IDOf(window->browser()->GetProfile())
                : std::string();
}

// A cover is auxiliary only while it covers: a full-screen primary window
// ordered onto the owner's full-screen Space would go full screen itself, on a
// Space of its own. Back from covering, it's primary again. If the cover ever
// fails, the fallback is to leave full screen, then swap.
void SetCoverBehavior(NSWindow* window, bool covering) {
  const NSWindowCollectionBehavior from =
      covering ? NSWindowCollectionBehaviorFullScreenPrimary
               : NSWindowCollectionBehaviorFullScreenAuxiliary;
  const NSWindowCollectionBehavior to =
      covering ? NSWindowCollectionBehaviorFullScreenAuxiliary
               : NSWindowCollectionBehaviorFullScreenPrimary;
  window.collectionBehavior = (window.collectionBehavior & ~from) | to;
}

}  // namespace

// --- Membership ---

ClairWindowGroup::ClairWindowGroup(std::string id) : id_(std::move(id)) {
  Groups().push_back(this);
}

ClairWindowGroup::~ClairWindowGroup() {
  std::erase(Groups(), this);
}

// static
void ClairWindowGroup::Join(ClairBrowserWindow* window) {
  if (g_joining) {
    g_joining->Add(window);
    return;
  }
  Profile* profile = window->browser()->GetProfile();
  // Asked before the window joins a group, which counts as regular only once
  // the window has its lists.
  const bool others_open = !RegularByActivation().empty();
  auto* group =
      new ClairWindowGroup(base::Uuid::GenerateRandomV4().AsLowercaseString());
  group->Add(window);
  group->shown_ = window;
  // Session restore's windows wait until it has finished.
  if (SessionRestore::IsRestoring(profile)) {
    Restored().push_back(window->GetWeakPtr());
    if (!ArrangeFallback().IsRunning()) {
      ArrangeFallback().Start(
          FROM_HERE, base::Seconds(15),
          base::BindOnce(&ClairWindowGroup::ArrangeRestoredWindows));
    }
  } else if (!others_open && !window->is_blank() &&
             ClairSpaceTabs::ForProfile(profile)->is_regular()) {
    // A window opened for a page with no other open, as by a link from another
    // app, takes in what the session restore its creation starts brings back,
    // behind its page.
    RestoreGroup() = group->weak_factory_.GetWeakPtr();
  }
}

// static
void ClairWindowGroup::Leave(ClairBrowserWindow* window) {
  ClairWindowGroup* group = Of(window);
  if (!group) {
    return;
  }
  const bool was_shown = group->shown_ == window;
  group->Remove(window);
  if (group->members_.empty()) {
    delete group;
    return;
  }
  if (browser_shutdown::IsTryingToQuit()) {
    return;
  }
  base::WeakPtr<ClairWindowGroup> weak = group->weak_factory_.GetWeakPtr();
  if (group->handing_over_) {
    return;
  }
  if (group->closing_) {
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(&ClairWindowGroup::ContinueClose, weak));
  } else if (was_shown) {
    // A shown member that closes, as by a close Clair didn't start of its only
    // tab, closes its group as the user's close does.
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(
                       [](base::WeakPtr<ClairWindowGroup> group) {
                         if (group) {
                           group->CloseByUser();
                         }
                       },
                       weak));
  }
}

// static
ClairWindowGroup* ClairWindowGroup::Of(const ClairBrowserWindow* window) {
  auto found = Membership().find(window);
  return found == Membership().end() ? nullptr : found->second;
}

void ClairWindowGroup::Add(ClairBrowserWindow* window) {
  members_.push_back(window);
  Membership()[window] = this;
  // A member that joins while the close asks, as a restore's browser, is asked
  // before the commit.
  if (asking_) {
    to_ask_.push_back(window->GetWeakPtr());
  }
  ScheduleKeptToday();
}

void ClairWindowGroup::Remove(ClairBrowserWindow* window) {
  // A full-screen owner that leaves under its cover leaves the cover as the
  // window, normally.
  OwnerClosing(window);
  std::erase(members_, window);
  Membership().erase(window);
  std::erase_if(holds_startup_show_, [window](const auto& weak) {
    return !weak || weak.get() == window;
  });
  if (cover_ == window) {
    cover_ = nullptr;
  }
  if (fullscreen_owner_ == window) {
    fullscreen_owner_ = nullptr;
  }
  if (shown_ == window) {
    shown_ = members_.empty() ? nullptr : members_.front().get();
    // Shown now without a Reveal(), if the group's close stops.
    if (shown_ && shown_->extensions()) {
      shown_->extensions()->FlushIfStale();
    }
  }
}

void ClairWindowGroup::Adopt(ClairBrowserWindow* window) {
  ClairWindowGroup* from = Of(window);
  if (from == this) {
    return;
  }
  if (from) {
    from->Remove(window);
    if (from->members_.empty()) {
      delete from;
    }
  }
  Add(window);
  // Its tabs' sessions name its old group.
  GroupTagsChanged(window);
}

// static
void ClairWindowGroup::GroupTagsChanged(ClairBrowserWindow* member) {
  if (member && member->space_tabs()) {
    member->space_tabs()->AllListsChanged();
  }
}

void ClairWindowGroup::SetID(std::string id) {
  if (id == id_) {
    return;
  }
  id_ = std::move(id);
  for (ClairBrowserWindow* member : members_) {
    GroupTagsChanged(member);
  }
}

void ClairWindowGroup::TakeIn(ClairBrowserWindow* other, bool at_frame) {
  if (!other || Of(other) == this) {
    return;
  }
  // A second browser of a profile hands its tabs to the first, as a closing
  // window does, and closes.
  if (ClairBrowserWindow* same = MemberFor(ProfileIDOf(other))) {
    if (!other->HandTabsTo(same)) {
      other->Close();
    }
    return;
  }
  Adopt(other);
  if (at_frame && shown_ && shown_ != other) {
    [other->ns_window() setFrame:shown_->ns_window().frame display:NO];
  }
}

std::vector<ClairBrowserWindow*> ClairWindowGroup::members() const {
  std::vector<ClairBrowserWindow*> members;
  for (ClairBrowserWindow* member : members_) {
    members.push_back(member);
  }
  return members;
}

ClairBrowserWindow* ClairWindowGroup::MemberFor(
    const std::string& profile_id) const {
  for (ClairBrowserWindow* member : members_) {
    if (ProfileIDOf(member) == profile_id && !member->browser()->IsDeleteScheduled()) {
      return member;
    }
  }
  return nullptr;
}

bool ClairWindowGroup::is_regular() const {
  return shown_ && shown_->ShowsSpaces();
}

std::string ClairWindowGroup::shown_space() const {
  return shown_ ? shown_->shown_space() : std::string();
}

// static
std::vector<ClairWindowGroup*> ClairWindowGroup::RegularByActivation() {
  std::vector<ClairWindowGroup*> groups;
  for (ClairWindowGroup* group : Groups()) {
    if (group->is_regular() && !group->handing_over_ && !group->IsClosing()) {
      groups.push_back(group);
    }
  }
  return groups;
}

// static
ClairWindowGroup* ClairWindowGroup::MostRecentlyActive(
    const ClairWindowGroup* except) {
  for (ClairWindowGroup* group : RegularByActivation()) {
    if (group != except && group->shown_ &&
        !group->shown_->browser()->IsDeleteScheduled() &&
        !IsRestored(group->shown_)) {
      return group;
    }
  }
  return nullptr;
}

void ClairWindowGroup::Activated() {
  auto it = std::ranges::find(Groups(), this);
  if (it != Groups().end() && it != Groups().begin()) {
    Groups().erase(it);
    Groups().insert(Groups().begin(), this);
  }
}

void ClairWindowGroup::ShownSpaceChanged(ClairBrowserWindow* member) {
  // A window session restore holds hasn't been arranged; what it shows
  // isn't the user's yet.
  if (member != shown_ || !is_regular() || IsRestored(member)) {
    return;
  }
  const std::string space = member->shown_space();
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  if (!store->Contains(space)) {
    return;
  }
  store->SetWindowSpace(id_, space);
  LastShownSpaces()[ProfileIDOf(member)] = space;
}

// --- Switching ---

void ClairWindowGroup::ShowSpace(
    const std::string& space,
    base::OnceCallback<void(ClairBrowserWindow*)> then,
    tabs::TabHandle tab) {
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  if (!is_regular() || !store->Contains(space)) {
    if (then) {
      std::move(then).Run(nullptr);
    }
    return;
  }
  const std::string profile = store->ProfileOf(space);
  // The group switches on purpose: start-up's shows are over for it.
  holds_startup_show_.clear();
  if (ProfileIDOf(shown_) == profile) {
    shown_->ShowSpace(space, /*again=*/false, tab.Get());
    if (then) {
      std::move(then).Run(shown_);
    }
    return;
  }
  const std::string previous = shown_space();
  EnsureMember(
      profile,
      base::BindOnce(
          [](base::WeakPtr<ClairWindowGroup> group, std::string space,
             std::string previous,
             base::OnceCallback<void(ClairBrowserWindow*)> then,
             tabs::TabHandle tab, ClairBrowserWindow* member) {
            if (!group || !member) {
              if (then) {
                std::move(then).Run(nullptr);
              }
              return;
            }
            // ClairUI hears that the window shows `space` coming from the
            // group's earlier Space, in place of the shown member, before
            // the member's tab shows it.
            member->BeginSwapIn(previous, group->shown_);
            member->ShowSpace(space, /*again=*/true, tab.Get());
            group->SwapTo(member, previous);
            if (then) {
              std::move(then).Run(member);
            }
          },
          weak_factory_.GetWeakPtr(), space, previous, std::move(then), tab));
}

void ClairWindowGroup::ShowSpaceInNewProfile() {
  const bool had_still =
      shown_ && shown_->still_tab() != tabs::TabHandle::Null();
  {
    // The profile is loaded, so the member shows the Space at once.
    base::AutoReset<bool> no_fallback(&opened_at_launch_, false);
    ShowSpace(shown_space());
  }
  if (had_still && shown_ && shown_->shows_no_tab()) {
    shown_->OpenCommandBar();
  }
}

void ClairWindowGroup::EnsureMember(
    const std::string& profile_id,
    base::OnceCallback<void(ClairBrowserWindow*)> done) {
  if (ClairBrowserWindow* member = MemberFor(profile_id)) {
    std::move(done).Run(member);
    return;
  }
  clair::ClairProfiles::Get()->Load(
      profile_id,
      base::BindOnce(
          [](base::WeakPtr<ClairWindowGroup> group, std::string profile_id,
             base::OnceCallback<void(ClairBrowserWindow*)> done,
             Profile* profile) {
            // No member joins a group that is closing.
            if (!group || !profile || !group->shown_ || group->IsClosing() ||
                !CanCreateBrowser(*profile)) {
              std::move(done).Run(nullptr);
              return;
            }
            // Loaded meanwhile by another request.
            if (ClairBrowserWindow* member = group->MemberFor(profile_id)) {
              std::move(done).Run(member);
              return;
            }
            BrowserWindowCreateParams params(*profile,
                                             /*from_user_gesture=*/true);
            params.initial_bounds = group->shown_->GetBounds();
            BrowserWindowInterface* browser = nullptr;
            {
              base::AutoReset<ClairWindowGroup*> joining(&g_joining,
                                                         group.get());
              browser = CreateBrowserWindow(std::move(params));
            }
            std::move(done).Run(browser ? ClairBrowserWindow::FromBrowser(browser)
                                        : nullptr);
          },
          weak_factory_.GetWeakPtr(), profile_id, std::move(done)));
}

void ClairWindowGroup::SwapTo(ClairBrowserWindow* member,
                              const std::string& previous_space) {
  if (!member || member == shown_ || Of(member) != this) {
    return;
  }
  // A page that asks as the window closes shows in its member; the Space last
  // shown stays the one the user closed the window on.
  const bool closing = member->IsClosingForGood();
  if (IsFullscreen()) {
    Cover(member);
    // The cover took the key window.
    if (!closing) {
      clair::ClairSpaceStore::Get()->SetLastSpace(member->shown_space());
      ShownSpaceChanged(member);
    }
    return;
  }
  ClairBrowserWindow* old = shown_;
  NSWindow* in = member->ns_window();
  NSWindow* out = old ? old->ns_window() : nil;
  const bool make_key = !out || out.keyWindow || out.mainWindow;
  if (out) {
    [in setFrame:out.frame display:NO];
  }
  shown_ = member;
  // ClairUI hears of the Space, and takes the outgoing window's sidebar,
  // before the window shows.
  [member->bridge() flush];
  const NSWindowAnimationBehavior in_behavior = in.animationBehavior;
  const NSWindowAnimationBehavior out_behavior = out.animationBehavior;
  in.animationBehavior = NSWindowAnimationBehaviorNone;
  out.animationBehavior = NSWindowAnimationBehaviorNone;
  [NSAnimationContext beginGrouping];
  NSAnimationContext.currentContext.duration = 0;
  member->Reveal(out, make_key);
  if (old) {
    old->Conceal(/*order_out=*/true);
  }
  [NSAnimationContext endGrouping];
  in.animationBehavior = in_behavior;
  out.animationBehavior = out_behavior;
  // The Space a new window shows: the swap took the key window, whether or not
  // AppKit reports the key change.
  if (closing) {
    return;
  }
  if (make_key) {
    clair::ClairSpaceStore::Get()->SetLastSpace(member->shown_space());
  }
  ShownSpaceChanged(member);
}

void ClairWindowGroup::ShowMember(ClairBrowserWindow* member) {
  if (!member || member == shown_ || Of(member) != this || !is_regular()) {
    return;
  }
  const std::string previous = shown_space();
  // The Space it showed, or else its active tab's.
  std::string space = member->shown_space();
  if (!clair::ClairSpaceStore::Get()->Contains(space)) {
    tabs::TabInterface* active =
        member->browser()->tab_strip_model()->GetActiveTab();
    space = active && member->space_tabs()
                ? member->space_tabs()->IntendedSpaceOf(active)
                : std::string();
  }
  if (space.empty()) {
    return;
  }
  member->BeginSwapIn(previous, shown_);
  member->ShowSpace(space, /*again=*/true);
  SwapTo(member, previous);
}

ClairBrowserWindow* ClairWindowGroup::fullscreen_owner() const {
  return fullscreen_owner_;
}

bool ClairWindowGroup::IsFullscreen() const {
  return fullscreen_owner_ &&
         (fullscreen_owner_->ns_window().styleMask & NSWindowStyleMaskFullScreen);
}

void ClairWindowGroup::Cover(ClairBrowserWindow* member) {
  ClairBrowserWindow* owner = fullscreen_owner_;
  if (!owner) {
    return;
  }
  if (member == owner) {
    Uncover();
    shown_ = owner;
    [owner->bridge() flush];
    owner->Reveal(nil, /*make_key=*/true);
    return;
  }
  NSWindow* owner_window = owner->ns_window();
  NSWindow* window = member->ns_window();
  ClairBrowserWindow* previous_cover = cover_;
  SetCoverBehavior(window, /*covering=*/true);
  // The owner's corners and window controls mustn't show around it, and it
  // lies over the menu bar's place too.
  member->SetCovering(true);
  [window setFrame:owner_window.frame display:NO];
  shown_ = member;
  cover_ = member;
  [member->bridge() flush];
  member->JoinActiveSpace();
  [owner_window addChildWindow:window ordered:NSWindowAbove];
  member->Reveal(nil, /*make_key=*/true);
  if (previous_cover && previous_cover != member) {
    [owner_window removeChildWindow:previous_cover->ns_window()];
    EndCovering(previous_cover);
    previous_cover->Conceal(/*order_out=*/true);
  } else if (!previous_cover) {
    // The owner stays in place under the cover; its pages are hidden.
    owner->Conceal(/*order_out=*/false);
  }
}

void ClairWindowGroup::Uncover() {
  ClairBrowserWindow* cover = cover_;
  if (!cover || !fullscreen_owner_) {
    return;
  }
  cover_ = nullptr;
  [fullscreen_owner_->ns_window() removeChildWindow:cover->ns_window()];
  EndCovering(cover);
  cover->Conceal(/*order_out=*/true);
}

// static
void ClairWindowGroup::EndCovering(ClairBrowserWindow* cover) {
  cover->SetCovering(false);
  SetCoverBehavior(cover->ns_window(), /*covering=*/false);
}

void ClairWindowGroup::OwnerClosing(ClairBrowserWindow* member) {
  if (!member || member != fullscreen_owner_ || !cover_) {
    return;
  }
  // Before the owner is ordered out, which would take its child window
  // with it.
  ClairBrowserWindow* cover = cover_;
  cover_ = nullptr;
  fullscreen_owner_ = nullptr;
  [member->ns_window() removeChildWindow:cover->ns_window()];
  EndCovering(cover);
  shown_ = cover;
  cover->Reveal(nil, /*make_key=*/true);
}

void ClairWindowGroup::FullscreenChanged(ClairBrowserWindow* member,
                                         bool entered) {
  if (entered) {
    if (member == shown_ && !cover_) {
      fullscreen_owner_ = member;
    }
    return;
  }
  if (member != fullscreen_owner_) {
    return;
  }
  fullscreen_owner_ = nullptr;
  ClairBrowserWindow* cover = cover_;
  if (!cover) {
    return;
  }
  // The cover becomes the window, at the owner's restored frame, and the
  // owner is ordered out: a normal swap.
  cover_ = nullptr;
  NSWindow* owner_window = member->ns_window();
  NSWindow* window = cover->ns_window();
  [owner_window removeChildWindow:window];
  EndCovering(cover);
  [window setFrame:owner_window.frame display:YES];
  shown_ = cover;
  cover->Reveal(owner_window, /*make_key=*/true);
  member->Conceal(/*order_out=*/true);
}

// --- Closing ---

void ClairWindowGroup::CloseByUser() {
  if (IsClosing() || handing_over_) {
    return;
  }
  // A page that asks before leaving shows its member (Activate()), which one
  // left hidden since start-up mustn't absorb.
  holds_startup_show_.clear();
  ClairWindowGroup* target = is_regular() && !browser_shutdown::IsTryingToQuit()
                                 ? MostRecentlyActive(this)
                                 : nullptr;
  if (!target) {
    // Chromium's close flow, member by member, hidden ones first: each that
    // leaves closes the next. Handing tabs on isn't closing: each member
    // closes once its strip empties.
    closing_ = true;
    committed_ = false;
    ++close_generation_;
    if (is_regular() && !browser_shutdown::IsTryingToQuit()) {
      // The last window asks every page first, hidden members first, so staying
      // keeps every tab.
      asking_ = true;
      to_ask_.clear();
      asked_ = nullptr;
      for (ClairBrowserWindow* member : members_) {
        if (member != shown_) {
          to_ask_.push_back(member->GetWeakPtr());
        }
      }
      if (shown_) {
        to_ask_.push_back(shown_->GetWeakPtr());
      }
      AskNext();
      return;
    }
    CloseNext();
    return;
  }
  // Each member's tabs go to the other group's member for that profile,
  // which the other group creates hidden if it has none. Its profile is
  // loaded, so that's at once.
  for (ClairBrowserWindow* member : members()) {
    const std::string profile = ProfileIDOf(member);
    target->EnsureMember(
        profile, base::BindOnce(
                     [](base::WeakPtr<ClairBrowserWindow> from,
                        ClairBrowserWindow* to) {
                       if (!from) {
                         return;
                       }
                       if (!to || !from->HandTabsTo(to)) {
                         // Nothing to hand on: it closes as Chromium would.
                         from->Close();
                       }
                     },
                     member->GetWeakPtr()));
  }
}

void ClairWindowGroup::CloseCancelled(ClairBrowserWindow* member) {
  if (Of(member) != this) {
    return;
  }
  if (!closing_) {
    // A close the group didn't start, as an extension's, stopped too: once
    // Chromium is done with it, the window stays on what it shows.
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(
                       [](base::WeakPtr<ClairBrowserWindow> member) {
                         if (member) {
                           member->SyncShownSpace();
                         }
                       },
                       member->GetWeakPtr()));
    return;
  }
  CancelClose();
}

void ClairWindowGroup::AskNext() {
  // Not while a member's pages are being asked: its answer goes on.
  if (!closing_ || !asking_ || asked_) {
    return;
  }
  while (!to_ask_.empty()) {
    base::WeakPtr<ClairBrowserWindow> next = to_ask_.front();
    to_ask_.erase(to_ask_.begin());
    if (!next || Of(next.get()) != this ||
        next->browser()->IsDeleteScheduled()) {
      continue;
    }
    // A hidden member stays hidden unless one of its pages asks: Chromium's
    // confirmation then activates the page's tab and window, which shows the
    // member (ClairBrowserWindow::Activate()). Having unload listeners, as
    // many pages do, isn't asking.
    asked_ = next;
    // Chromium's two steps for a quit: the pages are asked, and the member
    // waits at kBeforeUnloadConfirmed without unloading any until its
    // Close() (UnloadController::HandleBeforeClose()) or a reset.
    if (UnloadController::From(next->browser())
            ->RunBeforeUnloadForShutdown(
                /*skip_beforeunload=*/false,
                base::BindRepeating(&ClairWindowGroup::MemberAnswered,
                                    weak_factory_.GetWeakPtr(),
                                    close_generation_))) {
      // Its answer goes on, or stops the close.
      return;
    }
    asked_ = nullptr;
  }
  CommitClose();
}

void ClairWindowGroup::MemberAnswered(int generation, bool proceed) {
  if (generation != close_generation_ || !closing_) {
    return;
  }
  if (!proceed) {
    // Staying on a page, or a warning declined after the commit.
    CancelClose();
    return;
  }
  if (!asking_) {
    return;
  }
  asked_ = nullptr;
  // Not from inside the member's UnloadController, which may still be
  // running the callback.
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE,
      base::BindOnce(&ClairWindowGroup::AskNext, weak_factory_.GetWeakPtr()));
}

void ClairWindowGroup::CommitClose() {
  asking_ = false;
  committed_ = true;
  LastRegularClose() = base::Time::Now();
  clair::LastRegularWindowCloses();
  // The profiles an earlier reopen hasn't brought back yet, as one whose
  // member was still loading, stay listed; CloseNext() adds each member's.
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  reopen_before_commit_ = store->reopen_profiles();
  CloseNext();
}

void ClairWindowGroup::MarkClosingMember(ClairBrowserWindow* member) {
  ClairSpaceTabs* lists = member->space_tabs();
  if (!lists) {
    return;
  }
  // Before the member's close reaches SessionService::WindowClosing, which
  // keeps its tabs as the session has them for the next window.
  lists->WriteUnloadTags(member, /*unload=*/true);
  if (lists->HoldsTabsToKeep(member)) {
    clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
    std::vector<std::string> reopen = store->reopen_profiles();
    const std::string profile = ProfileIDOf(member);
    if (!std::ranges::contains(reopen, profile)) {
      reopen.push_back(profile);
      store->SetReopenProfiles(reopen);
    }
    KeptLoaded()[profile] = ScopedProfileKeepAlive::TryAcquire(
        member->browser()->GetProfile(),
        ProfileKeepAliveOrigin::kSessionRestore);
  }
}

void ClairWindowGroup::CancelClose() {
  if (!closing_) {
    return;
  }
  const bool was_committed = committed_;
  // Only the last regular window's close asks the pages before closing.
  const bool asked_pages = asking_ || committed_;
  closing_ = false;
  asking_ = false;
  committed_ = false;
  to_ask_.clear();
  asked_ = nullptr;
  const int generation = ++close_generation_;
  if (was_committed) {
    // The members still open keep their pins' tabs. The profiles waiting
    // for a reopen are those that waited before the commit, and those of the
    // members that already closed keeping tabs, which stay in their
    // profile's session until its member is next made.
    for (ClairBrowserWindow* member : members()) {
      if (member->space_tabs() && !member->browser()->IsDeleteScheduled()) {
        member->space_tabs()->WriteUnloadTags(member, /*unload=*/false);
        KeptLoaded().erase(ProfileIDOf(member));
      }
    }
    clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
    std::vector<std::string> reopen = reopen_before_commit_;
    for (const std::string& profile : store->reopen_profiles()) {
      if (!MemberFor(profile) && !std::ranges::contains(reopen, profile)) {
        reopen.push_back(profile);
      }
    }
    store->SetReopenProfiles(reopen);
  }
  reopen_before_commit_.clear();
  // The members whose pages agreed stop waiting to close, once the one that
  // refused has heard its answer; their answers to this close are ignored by
  // its number. A close started meanwhile keeps its own.
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(
                     [](base::WeakPtr<ClairWindowGroup> group, int generation,
                        bool asked_pages) {
                       if (!group || group->close_generation_ != generation) {
                         return;
                       }
                       for (ClairBrowserWindow* member : group->members()) {
                         if (asked_pages &&
                             !member->browser()->IsDeleteScheduled()) {
                           UnloadController::From(member->browser())
                               ->ResetBeforeUnloadForShutdown();
                         }
                       }
                       // The window stays on what it shows now.
                       if (ClairBrowserWindow* shown = group->shown()) {
                         shown->SyncShownSpace();
                       }
                     },
                     weak_factory_.GetWeakPtr(), generation, asked_pages));
}

void ClairWindowGroup::ContinueClose() {
  if (!closing_) {
    return;
  }
  if (!asking_) {
    CloseNext();
  } else if (!asked_) {
    // The member being asked left without answering.
    AskNext();
  }
}

void ClairWindowGroup::CloseNext() {
  if (!closing_ || asking_) {
    return;
  }
  ClairBrowserWindow* next = nullptr;
  for (ClairBrowserWindow* member : members_) {
    if (member != shown_ && !member->browser()->IsDeleteScheduled()) {
      next = member;
      break;
    }
  }
  if (!next && shown_ && !shown_->browser()->IsDeleteScheduled()) {
    next = shown_;
  }
  if (!next) {
    return;
  }
  if (committed_) {
    MarkClosingMember(next);
  }
  next->Close();
}

void ClairWindowGroup::MaybeCloseEmptyHiddenMember(ClairBrowserWindow* member) {
  // The full-screen owner under a cover holds the group's full screen.
  if (!member || member == fullscreen_owner_ || IsClosing() ||
      !IsHidden(member) || IsRestored(member) ||
      member->HasRealTabs() || member->browser()->IsDeleteScheduled()) {
    return;
  }
  member->Close();
}

// --- Opening ---

// static
std::string ClairWindowGroup::LastShownSpaceOf(const std::string& profile_id) {
  auto found = LastShownSpaces().find(profile_id);
  if (found == LastShownSpaces().end() ||
      clair::ClairSpaceStore::Get()->ProfileOf(found->second) != profile_id) {
    return std::string();
  }
  return found->second;
}

// static
std::string ClairWindowGroup::SpaceForNewWindow(Profile* profile) {
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  const std::string profile_id = clair::ClairProfiles::IDOf(profile);
  const std::string last = store->last_space();
  if (store->ProfileOf(last) == profile_id) {
    return last;
  }
  return SpaceOfProfile(profile_id);
}

// static
std::string ClairWindowGroup::SpaceOfProfile(const std::string& profile_id) {
  if (std::string space = LastShownSpaceOf(profile_id); !space.empty()) {
    return space;
  }
  for (const clair::Space& space : clair::ClairSpaceStore::Get()->spaces()) {
    if (space.profile == profile_id) {
      return space.id;
    }
  }
  return std::string();
}

// static
void ClairWindowGroup::OpenInSpace(
    const std::string& space,
    const GURL& url,
    base::OnceCallback<void(ClairBrowserWindow*)> then) {
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  if (!store->Contains(space)) {
    if (then) {
      std::move(then).Run(nullptr);
    }
    return;
  }
  if (ClairWindowGroup* group = MostRecentlyActive(nullptr)) {
    group->ShowSpace(
        space, base::BindOnce(
                   [](GURL url, base::OnceCallback<void(ClairBrowserWindow*)> then,
                      ClairBrowserWindow* member) {
                     if (member) {
                       member->OpenInShownSpace(url);
                       member->Activate();
                     }
                     if (then) {
                       std::move(then).Run(member);
                     }
                   },
                   url, std::move(then)));
    return;
  }
  // No window: a new one, on the Space.
  clair::ClairProfiles::Get()->Load(
      store->ProfileOf(space),
      base::BindOnce(
          [](std::string space, GURL url,
             base::OnceCallback<void(ClairBrowserWindow*)> then,
             Profile* profile) {
            ClairBrowserWindow* window = nullptr;
            if (profile && clair::ClairSpaceStore::Get()->Contains(space) &&
                CanCreateBrowser(*profile)) {
              BrowserWindowInterface* browser =
                  CreateBrowserWindow(BrowserWindowCreateParams(
                      *profile, /*from_user_gesture=*/true));
              window = browser ? ClairBrowserWindow::FromBrowser(browser)
                               : nullptr;
            }
            if (window) {
              window->OpenOnSpace(space, url);
              window->Show();
            }
            if (then) {
              std::move(then).Run(window);
            }
          },
          space, url, std::move(then)));
}

// static
ClairBrowserWindow* ClairWindowGroup::FrontWindow() {
  for (ClairWindowGroup* group : Groups()) {
    ClairBrowserWindow* window = group->shown_;
    if (window && !group->handing_over_ && !group->IsClosing() &&
        !window->browser()->IsDeleteScheduled() && !IsRestored(window)) {
      return window;
    }
  }
  return nullptr;
}

// static
void ClairWindowGroup::OpenEmptyWindow(Profile* profile,
                                       bool blank,
                                       const std::string& space) {
  if (!profile || !CanCreateBrowser(*profile)) {
    return;
  }
  BrowserWindowCreateParams params(*profile, /*from_user_gesture=*/true);
  params.clair_blank = blank;
  BrowserWindowInterface* browser = CreateBrowserWindow(std::move(params));
  ClairBrowserWindow* window =
      browser ? ClairBrowserWindow::FromBrowser(browser) : nullptr;
  if (!window) {
    return;
  }
  if (blank) {
    window->ShowNoTab(/*command_bar=*/false);
    window->OpenCommandBarWhenShown();
  } else {
    window->OpenOnSpace(space, GURL());
  }
  window->Show();
}

// static
void ClairWindowGroup::OpenBlankWindow() {
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  ClairBrowserWindow* front = FrontWindow();
  clair::ClairProfiles::Get()->Load(
      front && front->space_tabs() && front->space_tabs()->is_regular()
          ? ProfileIDOf(front)
          : store->ProfileOf(store->last_space()),
      base::BindOnce([](Profile* profile) {
        OpenEmptyWindow(profile, /*blank=*/true, std::string());
      }));
}

// static
void ClairWindowGroup::OpenNewWindow() {
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  const std::string space = store->last_space();
  clair::ClairProfiles::Get()->Load(
      store->ProfileOf(space), base::BindOnce(
                                   [](std::string space, Profile* profile) {
                                     if (!ReopenLastWindow(profile)) {
                                       OpenEmptyWindow(profile, /*blank=*/false,
                                                       space);
                                     }
                                   },
                                   space));
}

// static
bool ClairWindowGroup::OpenBesideBlankWindows() {
  if (!RegularByActivation().empty() ||
      std::ranges::none_of(ClairBrowserWindow::All(),
                           &ClairBrowserWindow::is_blank)) {
    return false;
  }
  OpenNewWindow();
  return true;
}

// static
Profile* ClairWindowGroup::ProfileForPage(Profile* last_used) {
  ClairBrowserWindow* front = FrontWindow();
  if (!front || !front->is_blank()) {
    return last_used;
  }
  if (ClairWindowGroup* group = MostRecentlyActive(nullptr)) {
    return group->shown_->browser()->GetProfile();
  }
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  Profile* profile = clair::ClairProfiles::Get()->LoadedProfile(
      store->ProfileOf(store->last_space()));
  return profile ? profile : last_used;
}

// static
void ClairWindowGroup::MoveAllTabs(ClairBrowserWindow* window,
                                   const std::string& space) {
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  if (!window || !window->is_blank() || !store->Contains(space) ||
      window->TodayRows().empty()) {
    return;
  }
  if (ClairWindowGroup* group = MostRecentlyActive(nullptr)) {
    group->TakeAllTabs(window, space);
    return;
  }
  // A new window, as one opened for a page: what the last window kept comes
  // back behind the tabs.
  clair::ClairProfiles::Get()->Load(
      store->ProfileOf(space),
      base::BindOnce(
          [](base::WeakPtr<ClairBrowserWindow> from, std::string space,
             Profile* profile) {
            // Its tabs may have closed, or a regular window opened, as the
            // profile loaded.
            if (!from || !profile || from->TodayRows().empty() ||
                !clair::ClairSpaceStore::Get()->Contains(space)) {
              return;
            }
            if (ClairWindowGroup* group = MostRecentlyActive(nullptr)) {
              group->TakeAllTabs(from.get(), space);
              return;
            }
            if (!CanCreateBrowser(*profile)) {
              return;
            }
            BrowserWindowInterface* browser =
                CreateBrowserWindow(BrowserWindowCreateParams(
                    *profile, /*from_user_gesture=*/true));
            ClairBrowserWindow* window =
                browser ? ClairBrowserWindow::FromBrowser(browser) : nullptr;
            ClairWindowGroup* group = window ? Of(window) : nullptr;
            if (!group) {
              return;
            }
            window->OpenOnSpace(space, GURL());
            group->TakeAllTabs(from.get(), space);
            window->Show();
          },
          window->GetWeakPtr(), space));
}

void ClairWindowGroup::TakeAllTabs(ClairBrowserWindow* window,
                                   const std::string& space) {
  const std::string profile = clair::ClairSpaceStore::Get()->ProfileOf(space);
  if (profile != ProfileIDOf(window)) {
    clair::ReopenAllTabs(window, space, weak_factory_.GetWeakPtr());
    return;
  }
  // The tab it shows, or its first while it shows none.
  tabs::TabInterface* row = window->HighlightedRow();
  if (!row) {
    row = window->TodayRows().front();
  }
  // The profile is loaded, so the member comes at once.
  EnsureMember(profile,
               base::BindOnce(
                   [](base::WeakPtr<ClairWindowGroup> group,
                      base::WeakPtr<ClairBrowserWindow> from, std::string space,
                      tabs::TabHandle shown, ClairBrowserWindow* member) {
                     if (!group || !from || !member ||
                         !from->HandAllTabsTo(member, space)) {
                       return;
                     }
                     group->shown_->ShowTab(shown.Get());
                     group->shown_->Activate();
                   },
                   weak_factory_.GetWeakPtr(), window->GetWeakPtr(), space,
                   row->GetHandle()));
}

// static
void ClairWindowGroup::HandOverToLastSpace(ClairBrowserWindow* window) {
  ClairWindowGroup* group = Of(window);
  if (!group || group->handing_over_ || window->browser()->IsDeleteScheduled()) {
    return;
  }
  // Its group takes no part from now on.
  group->handing_over_ = true;
  const std::string space = clair::ClairSpaceStore::Get()->last_space();
  std::vector<GURL> urls = window->PageURLs();
  if (urls.empty()) {
    urls.push_back(GURL());
  }
  // One window: the first page opens as any link does, which may wait for a
  // profile to load, and the rest follow it there.
  const GURL first = urls.front();
  urls.erase(urls.begin());
  OpenInSpace(space, first,
              base::BindOnce(
                  [](std::vector<GURL> rest, ClairBrowserWindow* member) {
                    if (!member) {
                      return;
                    }
                    for (const GURL& url : rest) {
                      member->OpenInShownSpace(url);
                    }
                  },
                  std::move(urls)));
  window->Close();
}

// --- Session restore ---

// static
void ClairWindowGroup::Start() {
  static bool started = false;
  if (started) {
    return;
  }
  started = true;
  LastRegularClose();
  // A relaunch, such as Restart and Update or an idle install, brings back
  // every window whatever the setting (software-updates spec, "Relaunch
  // preserves the browsing session").
  g_restore_windows =
      [NSUserDefaults.standardUserDefaults boolForKey:kRestoreWindowsKey] ||
      StartupBrowserCreator::WasRestarted();
  static base::NoDestructor<base::CallbackListSubscription> subscription(
      SessionRestore::RegisterOnSessionRestoredCallback(
          base::BindRepeating(&ClairWindowGroup::SessionRestored)));
}

// static
bool ClairWindowGroup::RestoresEveryWindow() {
  return g_restore_windows;
}

// static
bool ClairWindowGroup::HoldsShow(ClairBrowserWindow* window) {
  return IsRestored(window);
}

// static
bool ClairWindowGroup::TakeStartupShow(const ClairBrowserWindow* window) {
  ClairWindowGroup* group = Of(window);
  if (!group || !group->IsHidden(window)) {
    return false;
  }
  auto held = std::ranges::find_if(
      group->holds_startup_show_,
      [window](const auto& weak) { return weak.get() == window; });
  if (held == group->holds_startup_show_.end()) {
    return false;
  }
  // Start-up's Show() and Activate() come together: both are absorbed, and
  // the hold ends after the current task.
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(
                     [](base::WeakPtr<ClairWindowGroup> group,
                        base::WeakPtr<ClairBrowserWindow> window) {
                       if (group) {
                         std::erase_if(group->holds_startup_show_,
                                       [&window](const auto& weak) {
                                         return !weak || weak.get() == window.get();
                                       });
                       }
                     },
                     group->weak_factory_.GetWeakPtr(), *held));
  return true;
}

// static
void ClairWindowGroup::NoteRestoreActivation(ClairBrowserWindow* window) {
  if (IsRestored(window)) {
    LastActivatedByRestore() = window->GetWeakPtr();
  }
}

// static
void ClairWindowGroup::SessionRestored(Profile* profile, int tab_count) {
  // The profile's kept tabs are back, or there were none.
  if (profile && !profile->IsOffTheRecord()) {
    DoneReopening(clair::ClairProfiles::IDOf(profile));
  }
  // After the current task, when every profile session restore started on
  // has been restored.
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce([] {
        for (const auto& weak : Restored()) {
          if (weak && SessionRestore::IsRestoring(weak->browser()->GetProfile())) {
            return;
          }
        }
        ArrangeRestoredWindows();
      }));
}

// static
void ClairWindowGroup::ArrangeRestoredWindows() {
  std::vector<ClairBrowserWindow*> windows;
  for (const auto& weak : Restored()) {
    if (weak && !weak->browser()->IsDeleteScheduled()) {
      windows.push_back(weak.get());
    }
  }
  ClairBrowserWindow* last_active = LastActivatedByRestore().get();
  Restored().clear();
  LastActivatedByRestore() = nullptr;
  ArrangeFallback().Stop();
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();

  std::vector<ClairBrowserWindow*> regular;
  for (ClairBrowserWindow* window : windows) {
    if (window->ShowsSpaces()) {
      regular.push_back(window);
    } else {
      window->Show();
    }
  }

  // The group that takes in each profile the last window's close kept, once
  // this arrangement is done.
  ClairWindowGroup* arranged = nullptr;
  if (ClairWindowGroup* earlier = RestoreGroup().get();
      earlier && earlier->shown_ && !regular.empty()) {
    // A later profile's session restore: its browsers join the window the
    // first arrangement made, hidden. So do the browsers of a restore that a
    // window opened for a page started, whatever the restore setting.
    for (ClairBrowserWindow* other : regular) {
      earlier->TakeIn(other, /*at_frame=*/true);
    }
    // With restoring off, the window may have opened with no tab before the
    // Space's tabs came back.
    if (ClairBrowserWindow* shown = earlier->shown()) {
      shown->ShowTabRestoredAfterLaunch();
    }
    arranged = earlier;
  } else if (g_restore_windows) {
    // On: each window comes back as it was, its members gathered by the
    // group's tag on their tabs.
    for (ClairBrowserWindow* window : regular) {
      if (ClairWindowGroup* group = Of(window)) {
        group->opened_at_launch_ = true;
      }
    }
    std::map<std::string, std::vector<ClairBrowserWindow*>> by_tag;
    for (ClairBrowserWindow* window : regular) {
      const std::string tag = window->RestoredGroupTag();
      if (tag.empty()) {
        window->Show();
      } else {
        by_tag[tag].push_back(window);
      }
    }
    for (auto& [tag, members] : by_tag) {
      // Session restore restores each profile in turn: a group an earlier
      // arrangement made for this tag takes these members, hidden, and
      // shows the one of its Space's profile.
      ClairWindowGroup* existing = nullptr;
      for (ClairWindowGroup* candidate : Groups()) {
        if (candidate->id_ == tag &&
            std::ranges::none_of(members, [candidate](ClairBrowserWindow* m) {
              return Of(m) == candidate;
            })) {
          existing = candidate;
          break;
        }
      }
      if (existing && existing->shown_) {
        const std::string space = store->WindowSpace(tag);
        for (ClairBrowserWindow* member : members) {
          existing->TakeIn(member, /*at_frame=*/true);
          if (Of(member) == existing && !space.empty() &&
              store->ProfileOf(space) == ProfileIDOf(member)) {
            member->ShowRestoredSpace(space);
            existing->ShowMember(member);
          }
        }
        continue;
      }
      ClairBrowserWindow* lead = members.front();
      ClairWindowGroup* group = Of(lead);
      if (!group) {
        continue;
      }
      if (!arranged ||
          std::ranges::find(members, last_active) != members.end()) {
        arranged = group;
      }
      if (std::ranges::none_of(Groups(), [&tag](ClairWindowGroup* other) {
            return other->id_ == tag;
          })) {
        group->SetID(tag);
      }
      for (ClairBrowserWindow* other : members) {
        group->TakeIn(other, /*at_frame=*/false);
      }
      // The member of the Space the window showed, on the tab Chromium
      // restored as its selected one.
      const std::string space = store->WindowSpace(tag);
      ClairBrowserWindow* shown =
          space.empty() ? nullptr : group->MemberFor(store->ProfileOf(space));
      if (!shown) {
        shown = lead;
      }
      group->shown_ = shown;
      if (!space.empty() && store->ProfileOf(space) == ProfileIDOf(shown)) {
        shown->ShowRestoredSpace(space);
      } else {
        shown->ShowRestoredSpace(shown->shown_space());
      }
      for (ClairBrowserWindow* member : group->members()) {
        if (member != shown) {
          [member->ns_window() setFrame:shown->ns_window().frame display:NO];
        }
      }
      shown->Show();
      // A member standing in for one of a profile session restore hasn't
      // reached yet leaves the group's Space as it was.
      if (space.empty() || store->ProfileOf(space) == ProfileIDOf(shown)) {
        group->ShownSpaceChanged(shown);
      }
    }
  } else if (!regular.empty()) {
    // Off, as Arc by default: one window, at the frame of the one last
    // active, on the Space last shown, on its tab last active, or no tab when
    // it has none open.
    ClairBrowserWindow* lead =
        last_active && std::ranges::find(regular, last_active) != regular.end()
            ? last_active
            : regular.front();
    ClairWindowGroup* group = Of(lead);
    if (group) {
      RestoreGroup() = group->weak_factory_.GetWeakPtr();
      group->opened_at_launch_ = true;
      arranged = group;
    }
    for (ClairBrowserWindow* other : regular) {
      if (group) {
        group->TakeIn(other, /*at_frame=*/false);
      }
    }
    if (group) {
      const std::string space = store->last_space();
      const NSRect frame = lead->ns_window().frame;
      group->EnsureMember(
          store->ProfileOf(space),
          base::BindOnce(
              [](base::WeakPtr<ClairWindowGroup> group, std::string space,
                 NSRect frame, ClairBrowserWindow* member) {
                if (!group) {
                  return;
                }
                if (!member) {
                  member = group->shown_;
                  space = member ? member->shown_space() : std::string();
                }
                if (!member) {
                  return;
                }
                group->shown_ = member;
                [member->ns_window() setFrame:frame display:NO];
                member->ShowSpaceAtLaunch(space);
                member->Show();
                group->ShownSpaceChanged(member);
              },
              group->weak_factory_.GetWeakPtr(), space, frame));
    }
  }

  // Start-up still shows and activates the browsers it restored; one left
  // hidden absorbs the first such call, until its group next switches.
  for (ClairBrowserWindow* window : windows) {
    if (ClairWindowGroup* group = Of(window)) {
      group->holds_startup_show_.push_back(window->GetWeakPtr());
    }
  }

  std::set<std::string> ids;
  for (ClairWindowGroup* group : Groups()) {
    ids.insert(group->id_);
  }
  store->KeepWindows(ids);
  ScheduleKeptToday();
  // The windows above showed after the blank ones.
  if (last_active && last_active->is_blank()) {
    last_active->Activate();
  }

  // A restore that brought nothing back, as of a profile whose tabs were all
  // pins', still lets the window opened for a page take in the others'.
  if (ClairWindowGroup* earlier = RestoreGroup().get();
      !arranged && earlier && earlier->shown_ && !earlier->IsClosing()) {
    arranged = earlier;
  }
  if (arranged) {
    arranged->ReopenProfiles();
  }
}

void ClairWindowGroup::ReopenProfiles() {
  for (const std::string& profile_id :
       clair::ClairSpaceStore::Get()->reopen_profiles()) {
    if (ClairBrowserWindow* member = MemberFor(profile_id)) {
      // Its session restore has run, the member's creation's or the
      // launch's, or is running and takes it out when it finishes.
      if (!SessionRestore::IsRestoring(member->browser()->GetProfile())) {
        DoneReopening(profile_id);
      }
      continue;
    }
    // The member's creation restores the profile's session, whose browsers
    // join the group (ArrangeRestoredWindows), and SessionRestored() takes
    // the profile out of the list. A profile that can't be loaded, or whose
    // member restored nothing, leaves it now.
    // A group that closes meanwhile refuses the member, and the profile
    // stays listed for the next reopen.
    EnsureMember(profile_id,
                 base::BindOnce(
                     [](base::WeakPtr<ClairWindowGroup> group,
                        std::string profile_id, ClairBrowserWindow* member) {
                       if (!group || group->IsClosing()) {
                         return;
                       }
                       if (!member || !SessionRestore::IsRestoring(
                                          member->browser()->GetProfile())) {
                         DoneReopening(profile_id);
                       }
                     },
                     weak_factory_.GetWeakPtr(), profile_id));
  }
}

// --- Reopening ---

// static
bool ClairWindowGroup::ReopenLastWindow(Profile* profile) {
  if (!profile || profile->IsOffTheRecord() || profile->IsGuestSession() ||
      !clair::IsNativeLayerRunning() || !RegularByActivation().empty()) {
    return false;
  }
  // A window is on its way: the one session restore's arrangement shows. A
  // second Cmd+N opens no second window.
  if (!Restored().empty() || SessionRestore::IsRestoring(profile)) {
    return true;
  }
  if (!CanCreateBrowser(*profile)) {
    return false;
  }
  // Outside AppController's new-window flag, so Chromium's own rule decides:
  // with no tracked browser of the profile, its session, which holds what
  // the last window kept, is restored, browser-less, as a launch's; or one
  // window opens with no tab when nothing comes back.
  SessionService* service =
      SessionServiceFactory::GetForProfileForSessionRestore(profile);
  return service &&
         service->RestoreIfNecessary(StartupTabs(), /*restore_apps=*/false);
}

// static
bool ClairWindowGroup::RestoreLastWindow(Profile* profile) {
  if (!RegularByActivation().empty()) {
    return false;
  }
  Profile* owner = ClosedLastInBlankWindow();
  if (!owner) {
    return ReopenLastWindow(profile);
  }
  if (owner == profile) {
    return false;
  }
  // Another profile's: its own window, or a new blank one, takes it.
  TabRestoreServiceFactory::GetForProfile(owner)->RestoreMostRecentEntry(
      /*context=*/nullptr);
  return true;
}

// static
bool ClairWindowGroup::CanReopenLastWindow() {
  return clair::IsNativeLayerRunning() && RegularByActivation().empty() &&
         (!clair::ClairSpaceStore::Get()->reopen_profiles().empty() ||
          ClosedLastInBlankWindow());
}

// static
void ClairWindowGroup::ProfileRemoved(const std::string& profile_id) {
  DoneReopening(profile_id);
}
