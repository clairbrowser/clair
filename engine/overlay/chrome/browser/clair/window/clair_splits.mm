// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_splits.h"

#include <algorithm>
#include <cmath>
#include <set>
#include <string>
#include <utility>

#include "base/auto_reset.h"
#include "base/functional/bind.h"
#include "base/task/single_thread_task_runner.h"
#import "chrome/browser/clair/clair_pin_store.h"
#include "chrome/browser/clair/clair_profiles.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_peeks.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/sessions/session_restore.h"
#include "chrome/browser/sessions/tab_restore_service_factory.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/browser_window/public/browser_window_interface.h"
#include "chrome/browser/ui/navigator/browser_navigator.h"
#include "chrome/browser/ui/navigator/browser_navigator_params.h"
#include "chrome/browser/ui/tabs/split_tab_metrics.h"
#include "chrome/browser/ui/tabs/tab_enums.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "chrome/browser/ui/tabs/tab_strip_user_gesture_details.h"
#include "chrome/common/webui_url_constants.h"
#include "components/sessions/core/tab_restore_service.h"
#include "components/split_tabs/split_tab_visual_data.h"
#include "components/tabs/public/split_tab_data.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/navigation_handle.h"
#include "content/public/browser/page_navigator.h"
#include "content/public/browser/render_frame_host.h"
#include "content/public/browser/visibility.h"
#include "content/public/browser/web_contents.h"
#include "content/public/browser/web_contents_observer.h"
#include "content/public/common/referrer.h"
#include "ui/base/page_transition_types.h"
#include "url/gurl.h"

namespace {

// The strip of the native window holding `tab`, or null.
TabStripModel* StripOf(const tabs::TabInterface* tab) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  return holder ? holder->browser()->tab_strip_model() : nullptr;
}

// The ratio the divider allows (ClairHost.h, -setSplitRatio:ofTab:).
double ClampRatio(double ratio) {
  return std::isfinite(ratio) ? std::clamp(ratio, 0.05, 0.95) : 0.5;
}

split_tabs::SplitTabVisualData SideBySide(double ratio) {
  return split_tabs::SplitTabVisualData(split_tabs::SplitTabLayout::kSideBySide,
                                        ClampRatio(ratio));
}

// The pinned or favorited split whose two pages `panes` are, or empty.
std::string PinnedSplitOf(const std::vector<tabs::TabInterface*>& panes) {
  if (panes.size() != 2) {
    return std::string();
  }
  ClairSpaceTabs* lists =
      ClairSpaceTabs::ForWebContents(panes[0]->GetContents());
  if (!lists) {
    return std::string();
  }
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const clair::Pin* leading = store->Find(lists->PinOf(panes[0]));
  const clair::Pin* trailing = store->Find(lists->PinOf(panes[1]));
  return leading && trailing && leading->split == trailing->split
             ? leading->split
             : std::string();
}

// Keeps the pane of `tab`'s split focused last in the split's record, if it's a
// pinned or favorited one.
void KeepPinnedFocus(tabs::TabInterface* tab) {
  const std::vector<tabs::TabInterface*> panes = ClairSplits::PanesOf(tab);
  if (const std::string split = PinnedSplitOf(panes); !split.empty()) {
    clair::ClairPinStore::Get()->SetSplitFocus(
        split, ClairSplits::LastFocusedPane(tab) == panes[1] ? 1 : 0);
  }
}

}  // namespace

// Tells the splits when a pane's page takes keyboard focus, as when the
// user clicks in it, as Chromium's MultiContentsView does.
class ClairSplits::FocusWatcher : public content::WebContentsObserver {
 public:
  FocusWatcher(ClairSplits* owner, content::WebContents* contents)
      : content::WebContentsObserver(contents), owner_(owner) {}

  void OnWebContentsFocused(
      content::RenderWidgetHost* render_widget_host) override {
    owner_->PaneFocused(web_contents());
  }

 private:
  const raw_ptr<ClairSplits> owner_;
};

ClairSplits::ClairSplits(ClairBrowserWindow* window)
    : window_(window), model_(window->browser()->tab_strip_model()) {
  model_->AddObserver(this);
  // A window that session restore filled before this existed watches its
  // splits' panes, and ends those an earlier version saved with a pinned
  // tab's or favorite's page.
  for (const split_tabs::SplitTabId& split : model_->ListSplits()) {
    for (tabs::TabInterface* tab : model_->GetSplitData(split)->ListTabs()) {
      Watch(tab);
    }
    base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(&ClairSplits::LeaveOutPinnedPages,
                                  weak_factory_.GetWeakPtr(), split,
                                  /*restored=*/true));
  }
}

ClairSplits::~ClairSplits() {
  if (model_) {
    model_->RemoveObserver(this);
  }
}

// --- Queries ---

// static
std::vector<tabs::TabInterface*> ClairSplits::PanesOf(
    const tabs::TabInterface* tab) {
  TabStripModel* strip = StripOf(tab);
  if (!strip || !tab->IsSplit()) {
    return {};
  }
  const std::optional<split_tabs::SplitTabId> split = tab->GetSplit();
  if (!split || !strip->ContainsSplit(*split)) {
    return {};
  }
  std::vector<tabs::TabInterface*> panes =
      strip->GetSplitData(*split)->ListTabs();
  return panes.size() == 2 ? panes : std::vector<tabs::TabInterface*>();
}

// static
tabs::TabInterface* ClairSplits::PartnerOf(const tabs::TabInterface* tab) {
  for (tabs::TabInterface* pane : PanesOf(tab)) {
    if (pane != tab) {
      return pane;
    }
  }
  return nullptr;
}

// static
bool ClairSplits::IsLeading(const tabs::TabInterface* tab) {
  const std::vector<tabs::TabInterface*> panes = PanesOf(tab);
  return !panes.empty() && panes.front() == tab;
}

// static
double ClairSplits::RatioOf(const tabs::TabInterface* tab) {
  TabStripModel* strip = StripOf(tab);
  if (!strip || PanesOf(tab).empty()) {
    return 0.5;
  }
  return strip->GetSplitData(*tab->GetSplit())->visual_data()->split_ratio();
}

// static
tabs::TabInterface* ClairSplits::LastFocusedPane(tabs::TabInterface* tab) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  ClairPeeks* peeks = holder ? holder->peeks() : nullptr;
  const std::vector<tabs::TabInterface*> panes = PanesOf(tab);
  tabs::TabInterface* last = panes.empty() ? tab : panes.front();
  for (tabs::TabInterface* pane : panes) {
    // While a pane's Peek shows, the Peek is the active tab.
    tabs::TabInterface* peek = peeks ? peeks->PeekOf(pane) : nullptr;
    if (pane->IsActivated() || (peek && peek->IsActivated())) {
      return pane;
    }
    if (pane->GetLastActiveTime() > last->GetLastActiveTime()) {
      last = pane;
    }
  }
  return last;
}

// static
void ClairSplits::MarkFocusedPane(tabs::TabInterface* tab) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  ClairPeeks* peeks = holder ? holder->peeks() : nullptr;
  tabs::TabInterface* parent = peeks ? peeks->ParentOf(tab) : nullptr;
  tabs::TabInterface* pane = parent ? parent : tab;
  if (PanesOf(pane).empty() ||
      pane->GetContents()->GetVisibility() == content::Visibility::HIDDEN) {
    return;
  }
  // Chromium notes when a page was last active only as it's shown, and both
  // panes are shown together, in no particular order. Shown again, this one
  // is the later of the two, also for session restore.
  pane->GetContents()->WasShown();
  KeepPinnedFocus(pane);
}

int ClairSplits::IndexOf(const tabs::TabInterface* tab) const {
  return model_ && tab ? model_->GetIndexOfTab(tab) : TabStripModel::kNoTab;
}

// --- Commands ---

bool ClairSplits::Make(tabs::TabInterface* tab,
                       tabs::TabInterface* other,
                       bool other_leading,
                       double ratio,
                       tabs::TabInterface* focus) {
  const int tab_index = IndexOf(tab);
  const int other_index = IndexOf(other);
  ClairPeeks* peeks = window_->peeks();
  if (tab_index == TabStripModel::kNoTab ||
      other_index == TabStripModel::kNoTab || tab == other || tab->IsSplit() ||
      other->IsSplit() ||
      (peeks && (peeks->ParentOf(tab) || peeks->ParentOf(other)))) {
    return false;
  }
  std::vector<tabs::TabInterface*> panes;
  {
    base::AutoReset<bool> changing(&changing_, true);
    const split_tabs::SplitTabId split = strip()->AddToNewSplit(
        {tab_index, other_index}, SideBySide(ratio),
        split_tabs::SplitTabCreatedSource::kTabContextMenu);
    // AddToNewSplit keeps the strip's order; the leading pane is the one
    // asked for.
    tabs::TabInterface* leading = other_leading ? other : tab;
    if (strip()->GetSplitData(split)->ListTabs().front() != leading) {
      strip()->ReverseTabsInSplit(split);
    }
    panes = strip()->GetSplitData(split)->ListTabs();
  }
  if (focus) {
    ActivateTab(focus);
  }
  UpdateVisibility(panes);
  Changed(panes);
  return true;
}

void ClairSplits::MakeWithNewTab(tabs::TabInterface* tab) {
  const int index = IndexOf(tab);
  ClairPeeks* peeks = window_->peeks();
  if (index == TabStripModel::kNoTab || tab->IsSplit() ||
      (peeks && peeks->ParentOf(tab))) {
    return;
  }
  // A new tab page right after the tab, in the background until the split
  // shows it.
  NavigateParams params(window_->browser(), GURL(chrome::kChromeUINewTabURL),
                        ui::PAGE_TRANSITION_TYPED);
  params.disposition = WindowOpenDisposition::kNewBackgroundTab;
  params.tabstrip_index = index + 1;
  params.tabstrip_add_types = AddTabTypes::ADD_FORCE_INDEX;
  params.window_action = NavigateParams::WindowAction::kNoAction;
  Navigate(&params);
  content::WebContents* contents = params.navigated_or_inserted_contents;
  tabs::TabInterface* new_tab =
      contents ? tabs::TabInterface::MaybeGetFromContents(contents) : nullptr;
  if (!new_tab) {
    return;
  }
  // Its row is the split's, after the tab's in Today. A pinned tab's or
  // favorite's page reaches here as its copy.
  if (ClairSpaceTabs* lists = window_->space_tabs();
      lists && !lists->SpaceOf(tab).empty()) {
    lists->MoveTabBeside(new_tab, tab, /*after=*/true);
  }
  Make(tab, new_tab, /*other_leading=*/false, 0.5, new_tab);
}

// static
bool ClairSplits::IsLonePinnedPage(const tabs::TabInterface* tab,
                                   const tabs::TabInterface* partner) {
  ClairSpaceTabs* lists =
      tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
  const std::string pin = lists ? lists->PinOf(tab) : std::string();
  if (pin.empty()) {
    return false;
  }
  // A pinned or favorited split's pages are its own.
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const clair::Pin* record = store->Find(pin);
  const clair::Pin* other =
      partner ? store->Find(lists->PinOf(partner)) : nullptr;
  return !record || !other || record->split.empty() ||
         record->split != other->split;
}

// static
bool ClairSplits::CanSplit(const tabs::TabInterface* tab) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  if (!holder) {
    return false;
  }
  ClairSpaceTabs* lists = ClairSpaceTabs::ForWebContents(tab->GetContents());
  if (lists && !lists->PinOf(tab).empty()) {
    return true;
  }
  ClairPeeks* peeks = holder->peeks();
  return !tab->IsSplit() && !(peeks && peeks->ParentOf(tab));
}

// static
void ClairSplits::PlaceBeside(tabs::TabInterface* copy,
                              tabs::TabInterface* tab,
                              bool after) {
  ClairSpaceTabs* lists =
      copy ? ClairSpaceTabs::ForWebContents(copy->GetContents()) : nullptr;
  if (!lists || !tab) {
    return;
  }
  const std::string space = lists->SpaceOf(tab);
  if (!space.empty() && lists->SpaceOf(copy) != space) {
    lists->SetSpace(copy, space);
  }
  lists->MoveTabBeside(copy, tab, after);
}

tabs::TabInterface* ClairSplits::CopyOfPinned(tabs::TabInterface* tab) {
  ClairSpaceTabs* lists =
      tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
  if (!lists || lists->PinOf(tab).empty()) {
    return tab;
  }
  // As -[ClairBrowser duplicateTab:] copies a pinned tab, in the background:
  // the pin keeps its page, which stays where it is.
  return window_->DuplicateTab(tab, /*active=*/false);
}

tabs::TabInterface* ClairSplits::CopyOfPin(const std::string& pin) {
  ClairSpaceTabs* lists = window_->space_tabs();
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const clair::Pin* record = store->Find(pin);
  if (!lists || !window_->ShowsSpaces() || !record ||
      store->ProfileOf(*record) != clair::ClairProfiles::IDOf(lists->profile())) {
    return nullptr;
  }
  if (tabs::TabInterface* bound = lists->BoundTab(pin)) {
    return CopyOfPinned(bound);
  }
  // A closed pin stays closed: the copy opens at its pinned URL, unbound.
  const clair::TabLook look = record->look;
  tabs::TabInterface* copy = window_->OpenBackgroundTab(record->url);
  lists->SetLookOfCopy(copy, look);
  return copy;
}

void ClairSplits::Duplicate(tabs::TabInterface* tab) {
  const std::vector<tabs::TabInterface*> panes = PanesOf(tab);
  if (panes.size() != 2) {
    return;
  }
  // A pinned or favorited split's pages are copied as its menu's Duplicate
  // copies them, at the top.
  if (ClairSpaceTabs* lists =
          ClairSpaceTabs::ForWebContents(tab->GetContents())) {
    const clair::Pin* pin =
        clair::ClairPinStore::Get()->Find(lists->PinOf(panes[0]));
    if (pin && !pin->split.empty()) {
      DuplicatePinned(pin->split);
      return;
    }
  }
  const tabs::TabInterface* focused = LastFocusedPane(tab);
  std::vector<tabs::TabInterface*> copies;
  for (tabs::TabInterface* pane : panes) {
    tabs::TabInterface* copy = window_->DuplicateTab(pane, /*active=*/false);
    if (!copy) {
      return;
    }
    copies.push_back(copy);
  }
  ClairSpaceTabs* lists = window_->space_tabs();
  MakeDuplicate(copies, RatioOf(tab),
                lists ? lists->SplitNameOf(tab) : std::string(),
                focused == panes[1] ? 1 : 0, panes.back());
}

void ClairSplits::DuplicatePinned(const std::string& split) {
  ClairSpaceTabs* lists = window_->space_tabs();
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const clair::PinnedSplit* record = store->FindSplit(split);
  const std::vector<const clair::Pin*> pins =
      record ? store->PinsOfSplit(split) : std::vector<const clair::Pin*>();
  if (!lists || !window_->ShowsSpaces() || pins.size() != 2 ||
      store->ProfileOf(*pins[0]) != clair::ClairProfiles::IDOf(lists->profile())) {
    return;
  }
  // The pane focused last, which the record has unless its pages are open as a
  // split.
  tabs::TabInterface* lead = lists->BoundTab(pins[0]->id);
  tabs::TabInterface* trail = lists->BoundTab(pins[1]->id);
  const size_t focus_index = lead && trail && PartnerOf(lead) == trail
                                 ? (LastFocusedPane(lead) == trail ? 1 : 0)
                                 : record->focused_pane;
  std::vector<tabs::TabInterface*> copies;
  for (const clair::Pin* pin : pins) {
    tabs::TabInterface* copy = CopyOfPin(pin->id);
    if (!copy) {
      return;
    }
    copies.push_back(copy);
  }
  MakeDuplicate(copies, record->ratio, record->name, focus_index,
                /*above=*/nullptr);
}

void ClairSplits::MakeDuplicate(const std::vector<tabs::TabInterface*>& copies,
                                double ratio,
                                const std::string& name,
                                size_t focus_index,
                                tabs::TabInterface* above) {
  if (copies.size() != 2) {
    return;
  }
  // One Today row, below the split it copies or at the top.
  if (ClairSpaceTabs* lists = window_->space_tabs()) {
    if (above && lists->SpaceOf(above) == lists->SpaceOf(copies[0])) {
      lists->MoveTabBeside(copies[0], above, /*after=*/true);
    } else {
      lists->MoveTab(copies[0], 0);
    }
    lists->MoveTabBeside(copies[1], copies[0], /*after=*/true);
  }
  Make(copies[0], copies[1], /*other_leading=*/false, ratio,
       copies[std::min<size_t>(focus_index, 1)]);
  // A name is the split's, so once there is one.
  if (ClairSpaceTabs* lists = window_->space_tabs(); lists && !name.empty()) {
    lists->SetSplitName(copies[0], name);
  }
}

void ClairSplits::Replace(tabs::TabInterface* pane,
                          tabs::TabInterface* replacement) {
  tabs::TabInterface* partner = PartnerOf(pane);
  ClairPeeks* peeks = window_->peeks();
  if (!partner || !replacement || replacement == pane ||
      replacement == partner || replacement->IsSplit() ||
      IndexOf(replacement) == TabStripModel::kNoTab ||
      (peeks && peeks->ParentOf(replacement))) {
    return;
  }
  // A pinned split, which ends here, keeps the pane it had focused.
  MarkFocusedPane(model_->GetActiveTab());
  const bool pane_leading = IsLeading(pane);
  const split_tabs::SplitTabId split = *pane->GetSplit();
  const double ratio = RatioOf(pane);
  ClairSpaceTabs* lists = window_->space_tabs();
  // The split keeps its name, a Today split's or a pinned split's, whose record
  // the replacement isn't in.
  const std::string name = lists ? lists->SplitNameOf(pane) : std::string();
  std::vector<tabs::TabInterface*> panes;
  {
    base::AutoReset<bool> changing(&changing_, true);
    // Chromium's kReplace closes the replaced tab; Clair keeps it, so the
    // split ends and comes back, with its ID and ratio, around the other
    // pane and the replacement.
    strip()->RemoveSplit(split);
    std::vector<int> indices = {IndexOf(partner), IndexOf(replacement)};
    std::ranges::sort(indices);
    strip()->RestoreSplit(split, indices, SideBySide(ratio));
    tabs::TabInterface* leading = pane_leading ? replacement : partner;
    if (strip()->GetSplitData(split)->ListTabs().front() != leading) {
      strip()->ReverseTabsInSplit(split);
    }
    panes = strip()->GetSplitData(split)->ListTabs();
  }
  ActivateTab(replacement);
  if (lists) {
    lists->KeepSplitName(pane, std::string());
    lists->KeepSplitName(partner, name);
    lists->KeepSplitName(replacement, name);
  }
  // The replaced tab is the row right below the split's.
  if (lists && !lists->SpaceOf(pane).empty() && lists->PinOf(pane).empty()) {
    tabs::TabInterface* anchor = panes.back();
    if (!lists->SpaceOf(anchor).empty() && lists->PinOf(anchor).empty()) {
      lists->MoveTabBeside(pane, anchor, /*after=*/true);
    }
  }
  panes.push_back(pane);
  UpdateVisibility(panes);
  Changed(panes);
}

void ClairSplits::Swap(tabs::TabInterface* tab) {
  const std::vector<tabs::TabInterface*> panes = PanesOf(tab);
  if (panes.empty() || IndexOf(tab) == TabStripModel::kNoTab) {
    return;
  }
  {
    base::AutoReset<bool> changing(&changing_, true);
    strip()->ReverseTabsInSplit(*tab->GetSplit());
  }
  // A pinned or favorited split's pins follow their panes.
  if (const std::string split = PinnedSplitOf(panes); !split.empty()) {
    clair::ClairPinStore::Get()->SwapSplitPanes(split);
  }
  Changed(panes);
}

void ClairSplits::Separate(tabs::TabInterface* tab) {
  const std::vector<tabs::TabInterface*> panes = PanesOf(tab);
  if (panes.empty() || IndexOf(tab) == TabStripModel::kNoTab) {
    return;
  }
  {
    base::AutoReset<bool> changing(&changing_, true);
    strip()->RemoveSplit(*tab->GetSplit());
  }
  // Its name goes with it.
  if (ClairSpaceTabs* lists = window_->space_tabs()) {
    for (tabs::TabInterface* pane : panes) {
      lists->KeepSplitName(pane, std::string());
    }
  }
  UpdateVisibility(panes);
  Changed(panes);
}

void ClairSplits::SetRatio(tabs::TabInterface* tab, double ratio) {
  if (PanesOf(tab).empty() || IndexOf(tab) == TabStripModel::kNoTab) {
    return;
  }
  strip()->UpdateSplitRatio(*tab->GetSplit(), ClampRatio(ratio));
}

// --- Links ---

bool ClairSplits::OpenLink(content::WebContents* source,
                           const content::OpenURLParams& params,
                           base::OnceCallback<void(content::NavigationHandle&)>&
                               navigation_handle_callback,
                           content::WebContents** result) {
  tabs::TabInterface* source_tab =
      source ? tabs::TabInterface::MaybeGetFromContents(source) : nullptr;
  if (IndexOf(source_tab) == TabStripModel::kNoTab) {
    return false;
  }
  if (ClairPeeks* peeks = window_->peeks();
      peeks && peeks->ParentOf(source_tab)) {
    OpenBesideParent(source_tab, params, std::move(navigation_handle_callback));
    *result = source;
    return true;
  }
  return OpenBeside(source_tab, params, /*focus=*/true,
                    navigation_handle_callback, result);
}

void ClairSplits::OpenBesideParent(
    tabs::TabInterface* peek,
    const content::OpenURLParams& params,
    base::OnceCallback<void(content::NavigationHandle&)>
        navigation_handle_callback) {
  // Once the current task is done: the Peek's page is still opening the link.
  base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE,
      base::BindOnce(
          [](base::WeakPtr<ClairSplits> splits, tabs::TabHandle peek,
             content::OpenURLParams params,
             base::OnceCallback<void(content::NavigationHandle&)> callback) {
            ClairPeeks* peeks = splits ? splits->window_->peeks() : nullptr;
            tabs::TabInterface* parent =
                peeks ? peeks->ParentOf(peek.Get()) : nullptr;
            if (!parent) {
              return;
            }
            peeks->CloseThen(
                peek.Get(),
                base::BindOnce(
                    [](base::WeakPtr<ClairSplits> splits,
                       tabs::TabHandle parent, content::OpenURLParams params,
                       base::OnceCallback<void(content::NavigationHandle&)>
                           callback) {
                      tabs::TabInterface* page = parent.Get();
                      if (!splits ||
                          splits->IndexOf(page) == TabStripModel::kNoTab) {
                        return;
                      }
                      // Not over another tab the user has chosen meanwhile.
                      tabs::TabInterface* active =
                          splits->model_->GetActiveTab();
                      const bool focus =
                          active == page ||
                          (active && active == PartnerOf(page));
                      content::WebContents* opened = nullptr;
                      splits->OpenBeside(page, params, focus, callback, &opened);
                    },
                    splits, parent->GetHandle(), std::move(params),
                    std::move(callback)));
          },
          weak_factory_.GetWeakPtr(), peek->GetHandle(), params,
          std::move(navigation_handle_callback)));
}

bool ClairSplits::OpenBeside(
    tabs::TabInterface* page,
    const content::OpenURLParams& params,
    bool focus,
    base::OnceCallback<void(content::NavigationHandle&)>&
        navigation_handle_callback,
    content::WebContents** result) {
  content::WebContents* source = page->GetContents();
  tabs::TabInterface* partner = PartnerOf(page);
  if (!partner) {
    // A new tab right after the page, in the background, then the trailing,
    // focused pane of a split with it. Its row keeps the page's place. A
    // pinned tab's or favorite's page stays with its pin, and a copy of it
    // leads.
    page = CopyOfPinned(page);
    if (!page) {
      return false;
    }
    NavigateParams nav_params(window_->browser(), params.url, params.transition);
    nav_params.FillNavigateParamsFromOpenURLParams(params);
    nav_params.source_contents = source;
    nav_params.disposition = WindowOpenDisposition::kNewBackgroundTab;
    nav_params.tabstrip_index = IndexOf(page) + 1;
    nav_params.tabstrip_add_types =
        AddTabTypes::ADD_FORCE_INDEX | AddTabTypes::ADD_INHERIT_OPENER;
    nav_params.window_action = NavigateParams::WindowAction::kNoAction;
    base::WeakPtr<content::NavigationHandle> handle = Navigate(&nav_params);
    if (navigation_handle_callback && handle) {
      std::move(navigation_handle_callback).Run(*handle);
    }
    *result = nav_params.navigated_or_inserted_contents;
    SplitWithNewPage(page, *result, focus);
    return true;
  }
  // In a split, the link loads in the other pane, which Back returns from.
  content::NavigationController::LoadURLParams load_params(params);
  base::WeakPtr<content::NavigationHandle> handle =
      partner->GetContents()->GetController().LoadURLWithParams(load_params);
  if (navigation_handle_callback && handle) {
    std::move(navigation_handle_callback).Run(*handle);
  }
  if (focus) {
    ActivateTab(partner);
  }
  // The source, so WebContentsImpl::OpenURL() takes no new contents, as
  // Chromium's own split-pane navigation returns.
  *result = source;
  return true;
}

bool ClairSplits::OpenLink(content::WebContents* source,
                           std::unique_ptr<content::WebContents>& new_contents,
                           const GURL& target_url,
                           content::WebContents** result) {
  tabs::TabInterface* source_tab =
      source ? tabs::TabInterface::MaybeGetFromContents(source) : nullptr;
  if (IndexOf(source_tab) == TabStripModel::kNoTab) {
    return false;
  }
  *result = nullptr;
  if (ClairPeeks* peeks = window_->peeks();
      peeks && peeks->ParentOf(source_tab)) {
    if (target_url.is_valid()) {
      content::OpenURLParams params(target_url, content::Referrer(),
                                    WindowOpenDisposition::kNewSplitView,
                                    ui::PAGE_TRANSITION_LINK,
                                    /*is_renderer_initiated=*/true);
      params.user_gesture = true;
      params.initiator_origin =
          source->GetPrimaryMainFrame()->GetLastCommittedOrigin();
      OpenBesideParent(source_tab, params, {});
    }
    return true;
  }
  tabs::TabInterface* partner = PartnerOf(source_tab);
  if (!partner && !new_contents) {
    return false;
  }
  if (!partner) {
    // As for a link without a target: its contents, right after the page.
    source_tab = CopyOfPinned(source_tab);
    if (!source_tab) {
      return false;
    }
    NavigateParams nav_params(window_->browser(), std::move(new_contents));
    nav_params.source_contents = source;
    nav_params.url = target_url;
    // Already past the popup blocker, as chrome::AddWebContents says.
    nav_params.user_gesture = true;
    nav_params.disposition = WindowOpenDisposition::kNewBackgroundTab;
    nav_params.tabstrip_index = IndexOf(source_tab) + 1;
    nav_params.tabstrip_add_types =
        AddTabTypes::ADD_FORCE_INDEX | AddTabTypes::ADD_INHERIT_OPENER;
    nav_params.window_action = NavigateParams::WindowAction::kNoAction;
    Navigate(&nav_params);
    *result = nav_params.navigated_or_inserted_contents;
    SplitWithNewPage(source_tab, *result);
    return true;
  }
  if (target_url.is_valid()) {
    partner->GetContents()->GetController().LoadURL(
        target_url, content::Referrer(), ui::PAGE_TRANSITION_LINK,
        std::string());
  }
  ActivateTab(partner);
  return true;
}

void ClairSplits::SplitWithNewPage(tabs::TabInterface* source,
                                   content::WebContents* contents,
                                   bool focus) {
  tabs::TabInterface* tab =
      contents ? tabs::TabInterface::MaybeGetFromContents(contents) : nullptr;
  if (!tab || IndexOf(tab) == TabStripModel::kNoTab) {
    return;
  }
  // A pinned tab's or favorite's page is `source` as its copy, the first
  // Today row, so the split's row is the source's.
  Make(source, tab, /*other_leading=*/false, 0.5, focus ? tab : nullptr);
}

// --- Focus and visibility ---

void ClairSplits::PaneFocused(content::WebContents* contents) {
  tabs::TabInterface* tab =
      contents ? tabs::TabInterface::MaybeGetFromContents(contents) : nullptr;
  if (!tab || !tab->IsSplit() || tab->IsActivated() ||
      IndexOf(tab) == TabStripModel::kNoTab) {
    return;
  }
  // Not from inside the page's focus notification, and not once the user
  // has chosen another tab meanwhile.
  tabs::TabInterface* active = model_->GetActiveTab();
  base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE,
      base::BindOnce(
          [](base::WeakPtr<ClairSplits> splits, tabs::TabHandle handle,
             tabs::TabHandle was_active) {
            tabs::TabInterface* pane = handle.Get();
            tabs::TabInterface* now_active =
                splits ? splits->model_->GetActiveTab() : nullptr;
            if (!splits || !pane || !pane->IsSplit() || pane->IsActivated() ||
                (now_active ? now_active->GetHandle()
                            : tabs::TabHandle::Null()) != was_active) {
              return;
            }
            // A Peek open over the other pane closes first, while its page
            // still shows and can be pictured.
            ClairPeeks* peeks = splits->window_->peeks();
            if (tabs::TabInterface* parent =
                    peeks ? peeks->ParentOf(now_active) : nullptr;
                parent && PartnerOf(parent) == pane) {
              peeks->CloseShowing(now_active, pane);
              return;
            }
            splits->ActivateTab(pane);
          },
          weak_factory_.GetWeakPtr(), tab->GetHandle(),
          active ? active->GetHandle() : tabs::TabHandle::Null()));
}

void ClairSplits::Watch(tabs::TabInterface* tab) {
  if (!tab || watchers_.contains(tab->GetHandle())) {
    return;
  }
  watchers_[tab->GetHandle()] =
      std::make_unique<FocusWatcher>(this, tab->GetContents());
}

void ClairSplits::Unwatch(const tabs::TabInterface* tab) {
  if (tab) {
    watchers_.erase(tab->GetHandle());
  }
}

void ClairSplits::UpdateVisibility(
    const std::vector<tabs::TabInterface*>& panes) {
  content::WebContents* active = model_ ? model_->GetActiveWebContents() : nullptr;
  if (!active) {
    return;
  }
  const std::set<content::WebContents*> shown = window_->PagesShownWith(active);
  for (tabs::TabInterface* tab : panes) {
    if (!tab || IndexOf(tab) == TabStripModel::kNoTab) {
      continue;
    }
    content::WebContents* contents = tab->GetContents();
    contents->UpdateWebContentsVisibility(
        shown.contains(contents) && window_->IsVisible()
            ? content::Visibility::VISIBLE
            : content::Visibility::HIDDEN);
  }
}

void ClairSplits::LeadWith(split_tabs::SplitTabId split,
                           tabs::TabHandle leading) {
  tabs::TabInterface* tab = leading.Get();
  if (!model_ || !tab || !model_->ContainsSplit(split) ||
      tab->GetSplit() != split || IsLeading(tab)) {
    return;
  }
  base::AutoReset<bool> changing(&changing_, true);
  model_->ReverseTabsInSplit(split);
  Changed(PanesOf(tab));
}

void ClairSplits::LeaveOutPinnedPages(split_tabs::SplitTabId split,
                                      bool restored) {
  if (!model_ || !model_->ContainsSplit(split)) {
    return;
  }
  const std::vector<tabs::TabInterface*> panes =
      model_->GetSplitData(split)->ListTabs();
  if (panes.size() != 2) {
    return;
  }
  tabs::TabInterface* pinned = nullptr;
  for (size_t i = 0; i < panes.size(); ++i) {
    if (IsLonePinnedPage(panes[i], panes[1 - i])) {
      pinned = panes[i];
      break;
    }
  }
  if (!pinned) {
    return;
  }
  // Restored, as an earlier version saved it: the Today tab alone in the
  // split's place, and the page with its pin.
  if (restored) {
    Separate(pinned);
    return;
  }
  // Open Link in Split View: the copy takes the page's pane, the page staying
  // with its pin rather than becoming a row below, and the pane that was
  // focused stays so.
  tabs::TabInterface* active = model_->GetActiveTab();
  tabs::TabInterface* copy = CopyOfPinned(pinned);
  if (!copy || copy == pinned) {
    Separate(pinned);
    return;
  }
  const bool pinned_leading = IsLeading(pinned);
  PlaceBeside(copy, PartnerOf(pinned), /*after=*/!pinned_leading);
  Replace(pinned, copy);
  if (active && active != pinned && PartnerOf(active) == copy) {
    ActivateTab(active);
  }
}

void ClairSplits::KeepPinnedRatio(split_tabs::SplitTabId split) {
  if (!model_ || !model_->ContainsSplit(split)) {
    return;
  }
  const split_tabs::SplitTabData* data = model_->GetSplitData(split);
  if (const std::string pinned = PinnedSplitOf(data->ListTabs());
      !pinned.empty()) {
    clair::ClairPinStore::Get()->SetSplitRatio(
        pinned, data->visual_data()->split_ratio());
  }
}

void ClairSplits::Changed(const std::vector<tabs::TabInterface*>& panes) {
  if (ClairSpaceTabs* lists = window_->space_tabs()) {
    for (tabs::TabInterface* tab : panes) {
      if (tab) {
        lists->SplitChanged(tab);
      }
    }
  }
}

void ClairSplits::ActivateTab(tabs::TabInterface* tab) {
  const int index = IndexOf(tab);
  if (index != TabStripModel::kNoTab) {
    model_->ActivateTabAt(index,
                          TabStripUserGestureDetails(
                              TabStripUserGestureDetails::GestureType::kOther));
  }
}

// --- TabStripModelObserver ---

void ClairSplits::OnTabStripModelChanged(
    TabStripModel* model,
    const TabStripModelChange& change,
    const TabStripSelectionChange& selection) {
  if (change.type() == TabStripModelChange::kRemoved) {
    for (const auto& removed : change.GetRemove()->contents) {
      Unwatch(removed.tab);
    }
  }
  // A pane whose page Chromium replaces keeps its handle; its new page is
  // watched instead.
  if (change.type() == TabStripModelChange::kReplaced) {
    const TabStripModelChange::Replace* replace = change.GetReplace();
    if (replace->tab && watchers_.contains(replace->tab->GetHandle())) {
      watchers_[replace->tab->GetHandle()] =
          std::make_unique<FocusWatcher>(this, replace->new_contents);
    }
  }
  if (!selection.active_tab_changed() || !selection.old_tab ||
      !selection.new_tab) {
    return;
  }
  // Arc: focusing the other pane closes the Peek open over a pane
  // (docs/reference/arc-page.md, "Split view").
  ClairPeeks* peeks = window_->peeks();
  tabs::TabInterface* parent =
      peeks ? peeks->ParentOf(selection.old_tab.get()) : nullptr;
  if (parent && PartnerOf(parent) == selection.new_tab.get()) {
    base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(
                       [](base::WeakPtr<ClairBrowserWindow> window,
                          tabs::TabHandle peek) {
                         if (window && window->peeks() && peek.Get()) {
                           window->peeks()->Close(peek.Get());
                         }
                       },
                       window_->GetWeakPtr(), selection.old_tab->GetHandle()));
  }
}

void ClairSplits::OnTabWillBeRemoved(tabs::TabInterface* tab, int index) {
  // While both panes are still here: a split closes with the pane it had
  // focused, and one never shown since it was pinned hasn't been marked.
  KeepPinnedFocus(tab);
}

void ClairSplits::OnSplitTabChanged(const SplitTabChange& change) {
  if (change.model != model_) {
    return;
  }
  std::vector<tabs::TabInterface*> changed;
  switch (change.type) {
    case SplitTabChange::Type::kAdded: {
      const SplitTabChange::AddedChange* added = change.GetAddedChange();
      for (const auto& [tab, index] : added->tabs()) {
        changed.push_back(tab);
        Watch(tab);
      }
      // A split Chromium made, from Option+click or the link's context
      // menu, puts the page the link was clicked in, the active tab then,
      // in the leading pane. Session restore, Reopen Closed Tab and Reopen
      // Closed Window keep the order they saved.
      tabs::TabInterface* active = model_->GetActiveTab();
      Profile* profile = window_->browser()->GetProfile();
      sessions::TabRestoreService* tab_restore =
          TabRestoreServiceFactory::GetForProfile(profile);
      const bool restoring = SessionRestore::IsRestoring(profile) ||
                             (tab_restore && tab_restore->IsRestoring());
      if (!changing_ &&
          added->reason() ==
              SplitTabChange::SplitTabAddReason::kNewSplitTabAdded &&
          !restoring && active &&
          std::ranges::find(changed, active) != changed.end() &&
          changed.front() != active) {
        base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
            FROM_HERE,
            base::BindOnce(&ClairSplits::LeadWith, weak_factory_.GetWeakPtr(),
                           change.split_id, active->GetHandle()));
      }
      // A split Chromium made, restored or from Open Link in Split View, never
      // holds a pinned tab's or favorite's page, once its pane order is
      // settled.
      if (!changing_) {
        base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
            FROM_HERE, base::BindOnce(&ClairSplits::LeaveOutPinnedPages,
                                      weak_factory_.GetWeakPtr(),
                                      change.split_id, restoring));
      }
      break;
    }
    case SplitTabChange::Type::kRemoved:
      for (const auto& [tab, index] : change.GetRemovedChange()->tabs()) {
        changed.push_back(tab);
        Unwatch(tab);
      }
      break;
    case SplitTabChange::Type::kContentsChanged:
      for (const auto& [tab, index] :
           change.GetContentsChange()->prev_tabs()) {
        changed.push_back(tab);
        Unwatch(tab);
      }
      for (const auto& [tab, index] : change.GetContentsChange()->new_tabs()) {
        changed.push_back(tab);
        Watch(tab);
      }
      break;
    case SplitTabChange::Type::kVisualsChanged:
      if (model_->ContainsSplit(change.split_id)) {
        changed = model_->GetSplitData(change.split_id)->ListTabs();
        if (!change.GetVisualsChange()->is_intermediate()) {
          KeepPinnedRatio(change.split_id);
        }
      }
      break;
  }
  // Not from inside the strip's notification: its pages' visibility and the
  // lists' pushes follow once it's done.
  std::vector<tabs::TabHandle> handles;
  for (tabs::TabInterface* tab : changed) {
    if (tab) {
      handles.push_back(tab->GetHandle());
    }
  }
  base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(
                     [](base::WeakPtr<ClairSplits> splits,
                        std::vector<tabs::TabHandle> handles) {
                       if (!splits) {
                         return;
                       }
                       std::vector<tabs::TabInterface*> panes;
                       for (const tabs::TabHandle& handle : handles) {
                         if (tabs::TabInterface* tab = handle.Get()) {
                           panes.push_back(tab);
                         }
                       }
                       splits->UpdateVisibility(panes);
                       splits->Changed(panes);
                       if (ClairPeeks* peeks = splits->window_->peeks()) {
                         peeks->SplitsChanged();
                       }
                     },
                     weak_factory_.GetWeakPtr(), std::move(handles)));
}

void ClairSplits::OnTabStripModelDestroyed(TabStripModel* model) {
  watchers_.clear();
  model_ = nullptr;
}
