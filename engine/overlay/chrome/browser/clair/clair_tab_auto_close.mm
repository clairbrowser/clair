// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_tab_auto_close.h"

#import <Foundation/Foundation.h>

#include <algorithm>
#include <cstdlib>
#include <set>
#include <string>
#include <vector>

#include "base/functional/bind.h"
#include "base/location.h"
#include "base/no_destructor.h"
#include "base/strings/string_number_conversions.h"
#include "base/task/sequenced_task_runner.h"
#include "base/time/time.h"
#include "base/timer/timer.h"
#include "chrome/browser/clair/clair_sidebar_records.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_peeks.h"
#include "chrome/browser/clair/window/clair_splits.h"
#include "chrome/browser/sessions/session_restore.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "components/tabs/public/tab_interface.h"
#include "content/public/browser/web_contents.h"

namespace clair {

namespace {

// The choices Settings offers; any other stored value means the default.
constexpr int kChoices[] = {0, 12, 24, 72, 168};
constexpr int kDefaultHours = 72;
// How often the sweep runs.
constexpr base::TimeDelta kSweepInterval = base::Minutes(5);

// The length of one hour of the setting, and of the sweep's interval.
struct Clock {
  base::TimeDelta hour = base::Hours(1);
  base::TimeDelta interval = kSweepInterval;
};

Clock ReadClock() {
  Clock clock;
  int seconds = 0;
  if (const char* value = std::getenv(kAutoCloseHourSecondsVariable);
      value && base::StringToInt(value, &seconds) && seconds > 0) {
    clock.hour = base::Seconds(seconds);
    clock.interval = base::Seconds(1);
  }
  return clock;
}

// The stored value, read on each sweep so a change applies at the next.
std::optional<int> StoredHours() {
  id value = [NSUserDefaults.standardUserDefaults
      objectForKey:@(kCloseUnpinnedTabsAfterHoursKey)];
  if (![value isKindOfClass:NSNumber.class]) {
    return std::nullopt;
  }
  return [value intValue];
}

// The parent of the Peek `tab`, in its window, or null.
tabs::TabInterface* PeekParentOf(const tabs::TabInterface* tab) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  return holder && holder->peeks() ? holder->peeks()->ParentOf(tab) : nullptr;
}

// The Peek of `row`, in its window, or null.
tabs::TabInterface* PeekOf(const tabs::TabInterface* row) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(row);
  return holder && holder->peeks() ? holder->peeks()->PeekOf(row) : nullptr;
}

// When `row` stopped being looked at or in use, with its Peek.
base::Time IdleSince(tabs::TabInterface* row) {
  base::Time since = std::max(ClairBrowserWindow::LastActiveTime(row),
                              ClairSpaceTabs::LastUsed(row->GetContents()));
  if (tabs::TabInterface* peek = PeekOf(row)) {
    since = std::max(since, ClairSpaceTabs::LastUsed(peek->GetContents()));
  }
  return since;
}

// Null for no limit. Compared as a sweep decides, so that none runs on what was
// true before the Mac slept.
std::optional<base::Time>& SyncedTabsLimit() {
  static base::NoDestructor<std::optional<base::Time>> limit;
  return *limit;
}

class TabAutoClose {
 public:
  TabAutoClose() : clock_(ReadClock()) {
    timer_.Start(FROM_HERE, clock_.interval,
                 base::BindRepeating(&TabAutoClose::Sweep,
                                     base::Unretained(this)));
    // After a launch, once Clair's own restore callbacks have placed every
    // restored tab in its Space.
    restored_ = SessionRestore::RegisterOnSessionRestoredCallback(
        base::BindRepeating(&TabAutoClose::SessionRestored,
                            base::Unretained(this)));
  }

 private:
  void SessionRestored(Profile* profile, int tab_count) {
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE,
        base::BindOnce(&TabAutoClose::Sweep, base::Unretained(this)));
  }

  void Sweep() {
    const std::set<content::WebContents*> shown = ShownPages();
    // Every tab in use now counts from now, whatever the setting, so
    // turning it on doesn't close a tab used while it was Off. Every tab of
    // every window, Peeks and pinned tabs included: a pinned tab may become
    // a Today tab later, and keeps its time.
    for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
      ClairSpaceTabs* lists = window->space_tabs();
      Browser* browser = window->browser();
      if (!lists || !lists->is_regular() || !browser) {
        continue;
      }
      TabStripModel* strip = browser->tab_strip_model();
      for (int i = 0; i < strip->count(); ++i) {
        content::WebContents* contents = strip->GetWebContentsAt(i);
        if (shown.contains(contents) || IsPlayingOrCapturing(contents)) {
          lists->MarkInUse(contents);
        }
      }
    }
    const std::optional<int> hours = AutoCloseHoursFor(StoredHours());
    if (!hours) {
      return;
    }
    const base::Time now = base::Time::Now();
    const base::TimeDelta limit = clock_.hour * *hours;
    const bool holds_synced = SyncedTabsLimit() && now > *SyncedTabsLimit();
    // The idle rows, a split's panes together, collected before any closes.
    std::vector<std::vector<tabs::TabHandle>> closing;
    for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
      if (!lists->is_regular()) {
        continue;
      }
      std::set<const tabs::TabInterface*> seen;
      for (const std::string& space : lists->SpacesWithTabs()) {
        // A blank window's tabs stay.
        if (!lists->IsUserSpace(space)) {
          continue;
        }
        for (tabs::TabInterface* tab : lists->TabsIn(space)) {
          // A Peek goes with its row; a bound tab is a pinned tab's, a
          // folder's or a favorite's, and stays.
          if (seen.contains(tab) || PeekParentOf(tab) ||
              !lists->PinOf(tab).empty()) {
            continue;
          }
          // A Today split is one row: both panes idle, and both close.
          std::vector<tabs::TabInterface*> unit = {tab};
          if (tabs::TabInterface* partner = ClairSplits::PartnerOf(tab)) {
            unit.push_back(partner);
          }
          bool idle = true;
          for (tabs::TabInterface* pane : unit) {
            seen.insert(pane);
            idle = idle && lists->PinOf(pane).empty() &&
                   now - IdleSince(pane) >= limit &&
                   !(holds_synced &&
                     IsSyncedURL(RecordURLOf(pane->GetContents())));
          }
          if (!idle) {
            continue;
          }
          std::vector<tabs::TabHandle> handles;
          for (tabs::TabInterface* pane : unit) {
            handles.push_back(pane->GetHandle());
          }
          closing.push_back(std::move(handles));
        }
      }
    }
    // Each in the window that holds it now. None is shown, so no window's
    // tab or Space changes, and none closes.
    for (const std::vector<tabs::TabHandle>& handles : closing) {
      tabs::TabInterface* row = handles.front().Get();
      if (ClairBrowserWindow* holder =
              row ? ClairBrowserWindow::HolderOf(row) : nullptr) {
        holder->CloseTabsAutomatically(handles);
      }
    }
  }

  const Clock clock_;
  base::RepeatingTimer timer_;
  base::CallbackListSubscription restored_;
};

}  // namespace

// A window its group ordered out counts too, as its tab comes back with it.
std::set<content::WebContents*> ShownPages() {
  std::set<content::WebContents*> shown;
  for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
    Browser* browser = window->browser();
    if (!browser) {
      continue;
    }
    if (content::WebContents* active =
            browser->tab_strip_model()->GetActiveWebContents()) {
      shown.merge(window->PagesShownWith(active));
    }
    if (tabs::TabInterface* still = window->still_tab().Get()) {
      shown.insert(still->GetContents());
    }
  }
  return shown;
}

void CloseSyncedTabsUntil(std::optional<base::Time> until) {
  SyncedTabsLimit() = until;
}

std::optional<base::Time> SyncedTabsCloseUntil() {
  return SyncedTabsLimit();
}

std::optional<int> AutoCloseHoursFor(std::optional<int> stored) {
  const int hours =
      stored && std::ranges::contains(kChoices, *stored) ? *stored
                                                         : kDefaultHours;
  return hours == 0 ? std::nullopt : std::optional<int>(hours);
}

void StartTabAutoClose() {
  static base::NoDestructor<TabAutoClose> auto_close;
}

}  // namespace clair
