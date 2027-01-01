// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_sidebar_records.h"

#import <AppKit/AppKit.h>

#include <algorithm>
#include <limits>
#include <map>
#include <memory>
#include <optional>
#include <utility>

#include "base/apple/foundation_util.h"
#include "base/auto_reset.h"
#include "base/base64.h"
#include "base/callback_list.h"
#include "base/check.h"
#include "base/containers/span.h"
#include "base/functional/bind.h"
#include "base/functional/callback_helpers.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/raw_ref.h"
#include "base/memory/ref_counted_memory.h"
#include "base/strings/utf_string_conversions.h"
#include "base/task/sequenced_task_runner.h"
#include "base/time/time.h"
#include "base/timer/timer.h"
#include "base/uuid.h"
#include "chrome/browser/browser_process.h"
#include "chrome/browser/clair/clair_importer.h"
#include "chrome/browser/clair/clair_order_key.h"
#import "chrome/browser/clair/clair_pin_store.h"
#include "chrome/browser/clair/clair_profiles.h"
#include "chrome/browser/clair/clair_space_store.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/clair/clair_tab_auto_close.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_peeks.h"
#include "chrome/browser/clair/window/clair_space_session.h"
#include "chrome/browser/clair/window/clair_splits.h"
#include "chrome/browser/clair/window/clair_window_group.h"
#include "chrome/browser/profiles/keep_alive/profile_keep_alive_types.h"
#include "chrome/browser/profiles/keep_alive/scoped_profile_keep_alive.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/sessions/session_restore.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/tabs/tab_enums.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "components/favicon/content/content_favicon_driver.h"
#include "components/prefs/pref_registry_simple.h"
#include "components/prefs/pref_service.h"
#include "components/prefs/scoped_user_pref_update.h"
#include "components/tabs/public/tab_interface.h"
#include "content/public/browser/favicon_status.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/navigation_entry.h"
#include "content/public/browser/render_frame_host.h"
#include "content/public/browser/web_contents.h"
#include "ui/gfx/image/image.h"

namespace clair {

namespace {

constexpr char kID[] = "id";
constexpr char kKind[] = "kind";
constexpr char kProfileKind[] = "profile";
constexpr char kSpaceKind[] = "space";
constexpr char kFolderKind[] = "folder";
constexpr char kSplitKind[] = "split";
constexpr char kPinKind[] = "pin";
constexpr char kTabKind[] = "tab";
constexpr char kName[] = "name";
constexpr char kIcon[] = "icon";
constexpr char kOrder[] = "order";
constexpr char kSpace[] = "space";
constexpr char kProfile[] = "profile";
constexpr char kFolder[] = "folder";
constexpr char kSplit[] = "split";
constexpr char kPane[] = "pane";
constexpr char kRatio[] = "ratio";
constexpr char kURL[] = "url";
constexpr char kTitle[] = "title";
constexpr char kUsed[] = "used";
constexpr char kWith[] = "with";
constexpr char kIconKey[] = "iconKey";
constexpr char kIconData[] = "iconData";
constexpr char kStays[] = "stays";
constexpr char kDirectory[] = "directory";
constexpr char kDefault[] = "default";

// How long bringing tabs back may get no further before it gives up, as an
// export does.
constexpr base::TimeDelta kStallLimit = base::Minutes(1);

std::string StringOf(const base::DictValue& dict, std::string_view key) {
  const std::string* value = dict.FindString(key);
  return value ? *value : std::string();
}

// Sets `key` only when there is something to say.
void SetUnlessEmpty(base::DictValue& dict,
                    std::string_view key,
                    const std::string& value) {
  if (!value.empty()) {
    dict.Set(key, value);
  }
}

void SetLook(base::DictValue& record, const TabLook& look) {
  SetUnlessEmpty(record, kName, look.name);
  SetUnlessEmpty(record, kIcon, look.icon);
}

TabLook LookIn(const base::DictValue& record) {
  return TabLook{StringOf(record, kName), StringOf(record, kIcon)};
}

// The place a folder, a split or a pin names.
void SetPlace(base::DictValue& record, const PinContainer& container) {
  if (container.is_favorites()) {
    record.Set(kProfile, ClairProfiles::Get()->StoredIDOf(container.profile));
    return;
  }
  record.Set(kSpace, container.space);
  SetUnlessEmpty(record, kFolder, container.folder);
}

// The same, read: nullopt when its Space or profile isn't here.
std::optional<PinContainer> PlaceIn(const base::DictValue& record) {
  if (const std::string* profile = record.FindString(kProfile)) {
    const std::string directory = ClairProfiles::Get()->DirectoryOf(*profile);
    return directory.empty()
               ? std::nullopt
               : std::optional(PinContainer::OfProfile(directory));
  }
  const std::string space = StringOf(record, kSpace);
  if (!ClairSpaceStore::Get()->Contains(space)) {
    return std::nullopt;
  }
  return PinContainer::OfFolder(space, StringOf(record, kFolder));
}

// A window member of `profile` whose tabs are back, which Today tabs can join,
// or null.
ClairBrowserWindow* MemberFor(const std::string& profile) {
  for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
    ClairSpaceTabs* lists = window->space_tabs();
    if (window->browser() && lists && lists->is_regular() &&
        !window->is_blank() &&
        ClairProfiles::IDOf(lists->profile()) == profile &&
        !SessionRestore::IsRestoring(lists->profile())) {
      return window;
    }
  }
  return nullptr;
}

tabs::TabInterface* PeekOf(const tabs::TabInterface* row) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(row);
  return holder && holder->peeks() ? holder->peeks()->PeekOf(row) : nullptr;
}

// Whether a page would ask before it's left: a frame with a handler, in a page
// the user has used.
bool CouldAsk(content::WebContents* contents) {
  bool could = false;
  contents->GetPrimaryMainFrame()->ForEachRenderFrameHostWithAction(
      [&could](content::RenderFrameHost* frame) {
        could = frame->CouldDisplayBeforeUnloadDialog();
        return could ? content::RenderFrameHost::FrameIterationAction::kStop
                     : content::RenderFrameHost::FrameIterationAction::
                           kContinue;
      });
  return could;
}

// Whether closing `row` would take something from the user: a window shows it,
// it plays or records, or its page would ask, and the same for its Peek.
bool IsInUse(tabs::TabInterface* row,
             const std::set<content::WebContents*>& shown) {
  for (tabs::TabInterface* tab : {row, PeekOf(row)}) {
    content::WebContents* contents = tab ? tab->GetContents() : nullptr;
    if (contents && (shown.contains(contents) ||
                     IsPlayingOrCapturing(contents) || CouldAsk(contents))) {
      return true;
    }
  }
  return false;
}

// Closes `tab` without asking, so that Restore Last Closed Tab can bring it
// back. A window showing it shows no tab first.
void CloseQuietly(tabs::TabHandle handle) {
  tabs::TabInterface* tab = handle.Get();
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  if (!holder || !holder->browser()) {
    return;
  }
  if (holder->IsActiveRow(tab)) {
    holder->ShowNoTab(/*command_bar=*/false);
  }
  holder->CloseTabsAutomatically({handle});
}

// The title the page gave itself, or empty while it has none: a tab without one
// shows its address, which is no title to send elsewhere.
std::u16string PageTitleOf(content::WebContents* contents) {
  content::NavigationEntry* entry =
      contents->GetController().GetLastCommittedEntry();
  return entry ? entry->GetTitle() : std::u16string();
}

// Gives an unloaded tab's page its icon until it loads.
void SetPageIcon(content::WebContents* contents, const std::string& png) {
  content::NavigationEntry* entry =
      contents->GetController().GetLastCommittedEntry();
  gfx::Image image = gfx::Image::CreateFrom1xPNGBytes(base::as_byte_span(png));
  if (entry && !image.IsEmpty()) {
    entry->GetFavicon().image = image;
    entry->GetFavicon().valid = true;
  }
}

// The icon a record brings, as PNG data, or empty.
std::string IconDataIn(const base::DictValue& record) {
  std::string png;
  const std::string* data = record.FindString(kIconData);
  return data && base::Base64Decode(*data, &png) ? png : std::string();
}

// Ends the split of two Today tabs `tab` is in, if any.
void Unsplit(tabs::TabInterface* tab) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  if (ClairSplits::PartnerOf(tab) && holder && holder->splits()) {
    holder->splits()->Separate(tab);
  }
}

// Makes `lead` and `trail` a split of two Today tabs, or changes the one they
// are. Returns false when that has to wait: a window shows one of them, and the
// other's page would load beside it. With `force` it doesn't wait.
bool MakeSplit(tabs::TabInterface* lead,
               tabs::TabInterface* trail,
               double ratio,
               const std::string& name,
               bool force) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(lead);
  if (!holder || !holder->splits() ||
      holder != ClairBrowserWindow::HolderOf(trail)) {
    return true;
  }
  if (ClairSplits::PartnerOf(lead) != trail) {
    if (!force && (holder->IsActiveRow(lead) || holder->IsActiveRow(trail))) {
      return false;
    }
    Unsplit(lead);
    Unsplit(trail);
    if (!holder->splits()->Make(lead, trail, /*other_leading=*/false, ratio,
                                /*focus=*/nullptr)) {
      return true;
    }
  } else {
    if (!ClairSplits::IsLeading(lead)) {
      holder->splits()->Swap(lead);
    }
    holder->splits()->SetRatio(lead, ratio);
  }
  holder->space_tabs()->SetSplitName(lead, name);
  return true;
}

// Puts an unloaded tab at `url` in the place of `tab`, whose page isn't loaded
// either. What the tab was split with stays split with it. Returns null, and
// leaves the tab, for an address it can't open (AddUnloadedTodayTab).
tabs::TabInterface* ReplaceUnloaded(tabs::TabInterface* tab,
                                    const GURL& url,
                                    const std::string& title,
                                    const std::string& space,
                                    bool any_page) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  ClairSpaceTabs* lists = ClairSpaceTabs::ForWebContents(tab->GetContents());
  if (!holder || !lists) {
    return tab;
  }
  tabs::TabInterface* replacement =
      AddUnloadedTodayTab(holder, url, title, lists->LookOf(tab), space,
                          any_page);
  if (!replacement) {
    return nullptr;
  }
  tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
  const bool leading = ClairSplits::IsLeading(tab);
  const double ratio = ClairSplits::RatioOf(tab);
  const std::string name = lists->SplitNameOf(tab);
  Unsplit(tab);
  ClairSpaceTabs::SetRestoredLastUsed(
      replacement->GetContents(), ClairSpaceTabs::LastUsed(tab->GetContents()));
  ClairSpaceTabs::MoveRecordTag(tab->GetContents(),
                                replacement->GetContents());
  TabStripModel* strip = holder->browser()->tab_strip_model();
  if (const int index = strip->GetIndexOfTab(tab);
      index != TabStripModel::kNoTab) {
    strip->DetachAndDeleteWebContentsAt(index);
  }
  if (partner) {
    MakeSplit(leading ? replacement : partner, leading ? partner : replacement,
              ratio, name, /*force=*/true);
  }
  return replacement;
}

// Applies one set of changes.
class Change {
 public:
  explicit Change(const base::DictValue& changes)
      : changes_(changes),
        force_(changes.FindBool("force").value_or(false)),
        shown_(ShownPages()) {}

  base::DictValue Run() {
    std::vector<const base::DictValue*> tabs;
    if (const base::ListValue* put = changes_->FindList("put")) {
      PutSpaces(*put);
      PutPins(*put);
      for (const base::Value& value : *put) {
        if (const base::DictValue* record = value.GetIfDict();
            record && StringOf(*record, kKind) == kTabKind) {
          tabs.push_back(record);
        }
      }
    }
    for (const base::DictValue* record : tabs) {
      PutTab(*record);
    }
    for (const base::DictValue* record : tabs) {
      PutTodaySplit(*record);
    }
    for (const auto& [space, lists] : sorting_) {
      lists->SortByRecords(space);
    }
    Remove();
    return base::DictValue()
        .Set("kept", std::move(kept_))
        .Set("waiting", std::move(waiting_));
  }

 private:
  void PutSpaces(const base::ListValue& put) {
    std::vector<Space> spaces;
    for (const base::Value& value : put) {
      const base::DictValue* record = value.GetIfDict();
      if (!record || StringOf(*record, kKind) != kSpaceKind) {
        continue;
      }
      Space space{StringOf(*record, kID), StringOf(*record, kName),
                  StringOf(*record, kIcon),
                  ClairProfiles::Get()->DirectoryOf(StringOf(*record, kProfile)),
                  StringOf(*record, kOrder)};
      if (space.profile.empty()) {
        waiting_.Append(space.id);
        continue;
      }
      spaces.push_back(std::move(space));
    }
    std::vector<Space> applied = spaces;
    ClairSpaceStore::Get()->ApplyRecords(std::move(spaces));
    for (const Space& space : applied) {
      SetSpaceProfile(space.id, space.profile);
    }
  }

  // The pins to put later, and the splits they are in, whose page is open in
  // another profile than the one they go to. A page can't change profile. Among
  // another profile's favorites it closes, so it waits until it isn't in use. In
  // a Space it reopens, which needs the Space's profile.
  std::set<std::string> PinsToPutLater(const base::ListValue& put) {
    std::map<std::string, const base::DictValue*> splits;
    for (const base::Value& value : put) {
      if (const base::DictValue* record = value.GetIfDict();
          record && StringOf(*record, kKind) == kSplitKind) {
        splits[StringOf(*record, kID)] = record;
      }
    }
    std::set<std::string> later;
    for (const base::Value& value : put) {
      const base::DictValue* record = value.GetIfDict();
      if (!record || StringOf(*record, kKind) != kPinKind) {
        continue;
      }
      const std::string id = StringOf(*record, kID);
      const std::string split = StringOf(*record, kSplit);
      std::optional<PinContainer> place;
      if (split.empty()) {
        place = PlaceIn(*record);
      } else if (auto found = splits.find(split); found != splits.end()) {
        place = PlaceIn(*found->second);
      } else if (const PinnedSplit* known =
                     ClairPinStore::Get()->FindSplit(split)) {
        place = known->container;
      }
      tabs::TabInterface* tab = BoundTabOf(id);
      if (!tab) {
        tab = TabWithRecordID(id);
      }
      if (!place || !tab) {
        continue;
      }
      ClairSpaceTabs* lists =
          ClairSpaceTabs::ForWebContents(tab->GetContents());
      const std::string profile =
          place->is_favorites()
              ? place->profile
              : ClairSpaceStore::Get()->ProfileOf(place->space);
      if (!lists || ClairProfiles::IDOf(lists->profile()) == profile) {
        continue;
      }
      if (place->is_favorites()) {
        if (force_ || !IsInUse(tab, shown_)) {
          continue;
        }
      } else if (ClairProfiles::Get()->LoadedProfile(profile)) {
        continue;
      } else {
        ClairProfiles::Get()->Load(profile, base::DoNothing());
      }
      later.insert(id);
      if (!split.empty()) {
        later.insert(split);
      }
    }
    return later;
  }

  void PutPins(const base::ListValue& put) {
    const std::set<std::string> later = PinsToPutLater(put);
    std::vector<Folder> folders;
    std::vector<PinnedSplit> splits;
    std::vector<Pin> pins;
    std::vector<std::pair<std::string, std::string>> icons;
    for (const base::Value& value : put) {
      const base::DictValue* record = value.GetIfDict();
      if (!record) {
        continue;
      }
      const std::string id = StringOf(*record, kID);
      const std::string kind = StringOf(*record, kKind);
      if (kind != kFolderKind && kind != kSplitKind && kind != kPinKind) {
        continue;
      }
      const std::string split = StringOf(*record, kSplit);
      if (later.contains(id) || later.contains(split)) {
        waiting_.Append(id);
        continue;
      }
      const std::optional<PinContainer> place =
          split.empty() ? PlaceIn(*record) : std::optional(PinContainer());
      if (!place) {
        waiting_.Append(id);
        continue;
      }
      if (kind == kFolderKind) {
        folders.push_back({id, *place, StringOf(*record, kOrder),
                           StringOf(*record, kName)});
      } else if (kind == kSplitKind) {
        PinnedSplit item;
        item.id = id;
        item.container = *place;
        item.order = StringOf(*record, kOrder);
        item.ratio = record->FindDouble(kRatio).value_or(0.5);
        item.name = StringOf(*record, kName);
        splits.push_back(std::move(item));
      } else {
        Pin pin;
        pin.id = id;
        pin.container = *place;
        pin.order = StringOf(*record, kOrder);
        pin.url = GURL(StringOf(*record, kURL));
        pin.title = StringOf(*record, kTitle);
        pin.look = LookIn(*record);
        pin.split = split;
        pin.split_index = record->FindInt(kPane).value_or(0);
        pins.push_back(std::move(pin));
        if (std::string png = IconDataIn(*record); !png.empty()) {
          icons.emplace_back(id, std::move(png));
        }
      }
    }
    if (folders.empty() && splits.empty() && pins.empty()) {
      return;
    }
    std::vector<std::string> ids;
    for (const Pin& pin : pins) {
      ids.push_back(pin.id);
    }
    ApplyPinRecords(std::move(folders), std::move(splits), std::move(pins));
    // One whose Today tab couldn't reopen in its profile, as while its window
    // closes, is tried again.
    for (const std::string& id : ids) {
      if (TabWithRecordID(id) && !BoundTabOf(id)) {
        waiting_.Append(id);
      }
    }
    for (const auto& [id, png] : icons) {
      ClairPinStore::Get()->SetIcon(
          id, [[NSImage alloc]
                  initWithData:[NSData dataWithBytes:png.data()
                                              length:png.size()]]);
    }
  }

  // The tab of a pin that is a Today tab from now on, which lets go of it, or
  // null when its page isn't open.
  tabs::TabInterface* Unpinned(const std::string& id,
                               const std::string& space) {
    ClairPinStore* pins = ClairPinStore::Get();
    const Pin* pin = pins->Find(id);
    if (!pin) {
      return nullptr;
    }
    const bool same_profile =
        pins->ProfileOf(*pin) == ClairSpaceStore::Get()->ProfileOf(space);
    if (!pin->split.empty()) {
      SeparatePinnedSplit(pin->split);
    }
    tabs::TabInterface* bound = BoundTabOf(id);
    if (bound && same_profile) {
      ClairSpaceTabs::ForWebContents(bound->GetContents())
          ->UnbindToToday(bound, space, 0);
      pins->Remove(id, /*remember=*/false);
      return bound;
    }
    pins->Remove(id, /*remember=*/false);
    if (bound) {
      CloseQuietly(bound->GetHandle());
    }
    return nullptr;
  }

  void PutTab(const base::DictValue& record) {
    const std::string id = StringOf(record, kID);
    const std::string space = StringOf(record, kSpace);
    const std::string order = StringOf(record, kOrder);
    const std::string title = StringOf(record, kTitle);
    const GURL url(StringOf(record, kURL));
    const std::string profile = ClairSpaceStore::Get()->ProfileOf(space);
    if (!base::Uuid::ParseLowercase(id).is_valid() || !url.is_valid() ||
        !IsValidOrderKey(order)) {
      return;
    }
    ClairBrowserWindow* member = profile.empty() ? nullptr : MemberFor(profile);
    if (!member) {
      waiting_.Append(id);
      return;
    }
    tabs::TabInterface* tab = TabWithRecordID(id);
    if (!tab) {
      tab = Unpinned(id, space);
    }
    ClairSpaceTabs* lists = member->space_tabs();
    if (!tab) {
      // A backup also has this Mac's own pages, such as an extension's.
      tab = AddUnloadedTodayTab(member, url, title, LookIn(record), space,
                                /*any_page=*/force_);
      if (!tab) {
        // Sync never sends such an address. A backup's page would be missing.
        if (force_) {
          waiting_.Append(id);
        }
        return;
      }
    } else {
      if (ClairSpaceTabs::ForWebContents(tab->GetContents()) != lists) {
        // It reopens in the other profile, and gets the rest there.
        MoveTabToSpace(tab, space);
        waiting_.Append(id);
        return;
      }
      if (lists->SpaceOf(tab) != space) {
        MoveTabToSpace(tab, space);
      }
      const bool unloaded =
          tab->GetContents()->GetController().NeedsReload() &&
          !shown_.contains(tab->GetContents());
      if (unloaded && RecordURLOf(tab->GetContents()) != url) {
        if (tabs::TabInterface* replacement =
                ReplaceUnloaded(tab, url, title, space, /*any_page=*/force_)) {
          tab = replacement;
        } else if (force_) {
          waiting_.Append(id);
        }
      } else if (unloaded && !title.empty()) {
        content::WebContents* contents = tab->GetContents();
        contents->UpdateTitleForEntry(
            contents->GetController().GetLastCommittedEntry(),
            base::UTF8ToUTF16(title));
      }
      const TabLook look = LookIn(record);
      if (lists->LookOf(tab) != look) {
        lists->SetName(tab, look.name);
        lists->SetIcon(tab, look.icon);
      }
    }
    content::WebContents* contents = tab->GetContents();
    ClairSpaceTabs::SetRecordTag(contents, id, order);
    if (std::string png = IconDataIn(record);
        !png.empty() && contents->GetController().NeedsReload()) {
      SetPageIcon(contents, png);
    }
    const base::Time used = base::Time::FromMillisecondsSinceUnixEpoch(
        record.FindDouble(kUsed).value_or(0));
    if (used > ClairSpaceTabs::LastUsed(contents)) {
      lists->SetLastUsed(contents, used);
    }
    lists->TabChanged(contents);
    lists->ListChanged(space);
    sorting_[space] = lists;
  }

  void PutTodaySplit(const base::DictValue& record) {
    tabs::TabInterface* tab = TabWithRecordID(StringOf(record, kID));
    if (!tab) {
      return;
    }
    const base::DictValue* split = record.FindDict(kSplit);
    if (!split) {
      // The trailing pane's record doesn't name the split.
      if (ClairSplits::PartnerOf(tab) && ClairSplits::IsLeading(tab)) {
        Unsplit(tab);
      }
      return;
    }
    if (tabs::TabInterface* other = TabWithRecordID(StringOf(*split, kWith))) {
      if (!MakeSplit(tab, other, split->FindDouble(kRatio).value_or(0.5),
                     StringOf(*split, kName), force_)) {
        waiting_.Append(StringOf(record, kID));
      }
    }
  }

  // --- Removing ---

  void Remove() {
    const base::ListValue* remove = changes_->FindList("remove");
    if (!remove) {
      return;
    }
    std::vector<std::string> ids;
    for (const base::Value& value : *remove) {
      if (value.is_string()) {
        ids.push_back(value.GetString());
      }
    }
    // What is in something goes before it.
    ClairPinStore* pins = ClairPinStore::Get();
    for (const std::string& id : ids) {
      if (tabs::TabInterface* tab = TabWithRecordID(id)) {
        if (!force_ && IsInUse(tab, shown_)) {
          kept_.Append(id);
        } else {
          CloseQuietly(tab->GetHandle());
        }
      }
    }
    for (const std::string& id : ids) {
      if (pins->Find(id)) {
        RemovePinItem(id, ids);
      }
    }
    for (const std::string& id : ids) {
      if (pins->FindSplit(id)) {
        SeparatePinnedSplit(id);
      }
    }
    for (const std::string& id : ids) {
      if (const Folder* folder = pins->FindFolder(id)) {
        RemoveFolderKeepingItems(*folder);
      }
    }
    for (const std::string& id : ids) {
      if (ClairSpaceStore::Get()->Contains(id)) {
        RemoveSpaceKeepingItems(id);
        if (ClairSpaceStore::Get()->Contains(id)) {
          kept_.Append(id);
        }
      }
    }
  }

  void RemovePinItem(const std::string& id,
                     const std::vector<std::string>& ids) {
    ClairPinStore* pins = ClairPinStore::Get();
    tabs::TabInterface* bound = BoundTabOf(id);
    if (bound && !force_ && IsInUse(bound, shown_)) {
      kept_.Append(id);
      return;
    }
    // A split's pins go together in the store: where only one goes, the split
    // ends first.
    const Pin* partner = pins->PartnerOf(id);
    if (partner) {
      tabs::TabInterface* other = BoundTabOf(partner->id);
      if (!std::ranges::contains(ids, partner->id) ||
          (other && !force_ && IsInUse(other, shown_))) {
        SeparatePinnedSplit(pins->Find(id)->split);
        partner = nullptr;
      }
    }
    std::vector<tabs::TabHandle> open;
    if (bound) {
      open.push_back(bound->GetHandle());
    }
    if (tabs::TabInterface* other = partner ? BoundTabOf(partner->id)
                                            : nullptr) {
      open.push_back(other->GetHandle());
    }
    // Before its tab closes, whose own entry in the recently closed list then
    // brings the pin back with it.
    pins->Remove(id, /*remember=*/true);
    for (const tabs::TabHandle& handle : open) {
      CloseQuietly(handle);
    }
  }

  // What is still in the folder, which is in use or which the other Mac didn't
  // know, moves to where the folder is listed.
  void RemoveFolderKeepingItems(const Folder& folder) {
    ClairPinStore* pins = ClairPinStore::Get();
    const std::string id = folder.id;
    const PinContainer section = folder.container.Section();
    for (const std::string& child : pins->ChildrenOf(folder.Contents())) {
      if (pins->FindFolder(child)) {
        MoveFolder(child, section, std::numeric_limits<size_t>::max());
        continue;
      }
      const std::vector<const Pin*> panes = pins->PinsOfSplit(child);
      MovePin(panes.empty() ? child : panes[0]->id, section,
              std::numeric_limits<size_t>::max());
    }
    pins->RemoveFolder(id, /*remember=*/false);
  }

  const raw_ref<const base::DictValue> changes_;
  const bool force_;
  // What the windows showed before anything changed.
  const std::set<content::WebContents*> shown_;
  std::map<std::string, raw_ptr<ClairSpaceTabs>> sorting_;
  base::ListValue kept_;
  base::ListValue waiting_;
};

// Brings back the tabs of one profile after another. It deletes itself when
// done.
class TabsBack {
 public:
  explicit TabsBack(base::OnceCallback<void(bool)> done)
      : done_(std::move(done)) {
    for (const Space& space : ClairSpaceStore::Get()->spaces()) {
      if (!std::ranges::contains(profiles_, space.profile)) {
        profiles_.push_back(space.profile);
      }
    }
  }

  void Next() {
    stall_.Start(FROM_HERE, kStallLimit,
                 base::BindOnce(&TabsBack::Finish, base::Unretained(this),
                                false));
    while (index_ < profiles_.size() && MemberFor(profiles_[index_])) {
      ++index_;
    }
    if (index_ >= profiles_.size()) {
      Finish(true);
      return;
    }
    ClairWindowGroup* group = ClairWindowGroup::MostRecentlyActive(nullptr);
    if (!group) {
      Finish(false);
      return;
    }
    group->EnsureMember(profiles_[index_],
                        base::BindOnce(&TabsBack::HasMember,
                                       weak_factory_.GetWeakPtr()));
  }

 private:
  void HasMember(ClairBrowserWindow* member) {
    if (!member) {
      Finish(false);
      return;
    }
    Profile* profile = member->browser()->GetProfile();
    if (!SessionRestore::IsRestoring(profile)) {
      Continue();
      return;
    }
    // Chromium unloads a profile with its last window, which the user may close
    // meanwhile.
    keep_alive_ = ScopedProfileKeepAlive::TryAcquire(
        profile, ProfileKeepAliveOrigin::kSessionRestore);
    restored_ = SessionRestore::RegisterOnSessionRestoredCallback(
        base::BindRepeating(&TabsBack::SessionRestored,
                            weak_factory_.GetWeakPtr(), profile));
  }

  void SessionRestored(Profile* waiting_for, Profile* profile, int tab_count) {
    if (profile == waiting_for) {
      Continue();
    }
  }

  // In a task of its own: the tab lists hear of a restore too, and put the tabs
  // in their places then.
  void Continue() {
    ++index_;
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE,
        base::BindOnce(&TabsBack::Next, weak_factory_.GetWeakPtr()));
  }

  void Finish(bool all) {
    base::OnceCallback<void(bool)> done = std::move(done_);
    delete this;
    std::move(done).Run(all);
  }

  base::OnceCallback<void(bool)> done_;
  std::vector<std::string> profiles_;
  size_t index_ = 0;
  base::OneShotTimer stall_;
  base::CallbackListSubscription restored_;
  std::unique_ptr<ScopedProfileKeepAlive> keep_alive_;
  base::WeakPtrFactory<TabsBack> weak_factory_{this};
};

}  // namespace

GURL RecordURLOf(content::WebContents* contents) {
  const GURL committed = contents->GetLastCommittedURL();
  return committed.is_empty() ? contents->GetVisibleURL() : committed;
}

bool IsSyncedURL(const GURL& url) {
  return url.SchemeIsHTTPOrHTTPS() || url.SchemeIs("chrome");
}

tabs::TabInterface* TabWithRecordID(const std::string& id) {
  if (id.empty()) {
    return nullptr;
  }
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    for (const std::string& space : lists->SpacesWithTabs()) {
      // One an extension moved to a blank window left the sidebar.
      if (!lists->IsUserSpace(space)) {
        continue;
      }
      for (tabs::TabInterface* tab : lists->TabsIn(space)) {
        if (ClairSpaceTabs::RecordIDOf(tab->GetContents()) == id) {
          return tab;
        }
      }
    }
  }
  return nullptr;
}

// static
void ClairSidebarRecords::RegisterPrefs(PrefRegistrySimple* registry) {
  registry->RegisterBooleanPref(kKeepsSidebarRemovalsPref, false);
  registry->RegisterListPref(kSidebarRemovalsPref);
}

// static
ClairSidebarRecords* ClairSidebarRecords::Get() {
  static base::NoDestructor<ClairSidebarRecords> records(
      g_browser_process->local_state());
  return records.get();
}

ClairSidebarRecords::ClairSidebarRecords(PrefService* local_state)
    : prefs_(local_state) {
  CHECK(prefs_);
}

ClairSidebarRecords::~ClairSidebarRecords() = default;

base::DictValue ClairSidebarRecords::Read() {
  base::ListValue records;
  base::ListValue unread;
  ClairProfiles* profiles = ClairProfiles::Get();
  for (const ClairProfiles::Info& info : profiles->List()) {
    base::DictValue record = base::DictValue()
                                 .Set(kID, profiles->StoredIDOf(info.id))
                                 .Set(kKind, kProfileKind)
                                 .Set(kName, info.name)
                                 .Set(kDirectory, info.id);
    if (info.id == ClairProfiles::DefaultID()) {
      record.Set(kDefault, true);
    }
    records.Append(std::move(record));
  }
  ClairPinStore* pins = ClairPinStore::Get();
  // Every item of a section, at any depth.
  auto read_items = [&](auto&& self, const PinContainer& container) -> void {
    for (const std::string& id : pins->ChildrenOf(container)) {
      if (const Folder* folder = pins->FindFolder(id)) {
        base::DictValue record = base::DictValue()
                                     .Set(kID, id)
                                     .Set(kKind, kFolderKind)
                                     .Set(kOrder, folder->order)
                                     .Set(kName, folder->name);
        SetPlace(record, folder->container);
        records.Append(std::move(record));
        self(self, folder->Contents());
        continue;
      }
      std::vector<const Pin*> panes;
      if (const PinnedSplit* split = pins->FindSplit(id)) {
        panes = pins->PinsOfSplit(id);
        base::DictValue record = base::DictValue()
                                     .Set(kID, id)
                                     .Set(kKind, kSplitKind)
                                     .Set(kOrder, split->order)
                                     .Set(kRatio, split->ratio);
        SetUnlessEmpty(record, kName, split->name);
        SetPlace(record, split->container);
        // A split goes with both its pages or not at all.
        if (!std::ranges::all_of(
                panes, [](const Pin* pin) { return IsSyncedURL(pin->url); })) {
          record.Set(kStays, true);
        }
        records.Append(std::move(record));
      } else if (const Pin* pin = pins->Find(id)) {
        panes = {pin};
      }
      const bool stays = !std::ranges::all_of(
          panes, [](const Pin* pin) { return IsSyncedURL(pin->url); });
      for (const Pin* pin : panes) {
        base::DictValue record = base::DictValue()
                                     .Set(kID, pin->id)
                                     .Set(kKind, kPinKind)
                                     .Set(kURL, pin->url.spec())
                                     .Set(kTitle, pin->title);
        SetLook(record, pin->look);
        if (pin->split.empty()) {
          record.Set(kOrder, pin->order);
          SetPlace(record, pin->container);
        } else {
          record.Set(kSplit, pin->split);
          record.Set(kPane, pin->split_index);
        }
        SetUnlessEmpty(record, kIconKey, pins->IconKeyOf(pin->id));
        if (stays) {
          record.Set(kStays, true);
        }
        records.Append(std::move(record));
      }
    }
  };
  for (const ClairProfiles::Info& info : profiles->List()) {
    read_items(read_items, PinContainer::OfProfile(info.id));
  }
  std::set<std::string> seen;
  for (const Space& space : ClairSpaceStore::Get()->spaces()) {
    base::DictValue record =
        base::DictValue()
            .Set(kID, space.id)
            .Set(kKind, kSpaceKind)
            .Set(kName, space.name)
            .Set(kProfile, profiles->StoredIDOf(space.profile))
            .Set(kOrder, space.order);
    SetUnlessEmpty(record, kIcon, space.icon);
    records.Append(std::move(record));
    read_items(read_items, PinContainer::OfSpace(space.id));
    ClairBrowserWindow* member = MemberFor(space.profile);
    if (!member) {
      unread.Append(space.id);
      continue;
    }
    ClairSpaceTabs* lists = member->space_tabs();
    const std::vector<ClairSpaceTabs::RecordRow> rows =
        lists->RecordRows(space.id, seen);
    std::map<tabs::TabHandle, std::string> ids;
    for (const ClairSpaceTabs::RecordRow& row : rows) {
      ids[row.tab] = row.id;
    }
    for (const ClairSpaceTabs::RecordRow& row : rows) {
      tabs::TabInterface* tab = row.tab.Get();
      content::WebContents* contents = tab->GetContents();
      const GURL url = RecordURLOf(contents);
      base::DictValue item =
          base::DictValue()
              .Set(kID, row.id)
              .Set(kKind, kTabKind)
              .Set(kSpace, space.id)
              .Set(kOrder, row.order)
              .Set(kURL, url.spec())
              .Set(kTitle, base::UTF16ToUTF8(PageTitleOf(contents)))
              .Set(kUsed, static_cast<double>(
                              ClairSpaceTabs::LastUsed(contents)
                                  .InMillisecondsSinceUnixEpoch()));
      SetLook(item, lists->LookOf(tab));
      if (content::NavigationEntry* entry =
              contents->GetController().GetLastCommittedEntry();
          entry && entry->GetFavicon().valid) {
        // The address, or for an icon a record brought, nothing: it came from
        // where it would go.
        SetUnlessEmpty(item, kIconKey,
                       entry->GetFavicon().url.possibly_invalid_spec());
      }
      tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
      auto with = partner ? ids.find(partner->GetHandle()) : ids.end();
      if (with != ids.end() && ClairSplits::IsLeading(tab)) {
        base::DictValue split = base::DictValue()
                                    .Set(kWith, with->second)
                                    .Set(kRatio, ClairSplits::RatioOf(tab));
        SetUnlessEmpty(split, kName, lists->SplitNameOf(tab));
        item.Set(kSplit, std::move(split));
      }
      if (!IsSyncedURL(url)) {
        item.Set(kStays, true);
      }
      records.Append(std::move(item));
    }
  }
  return base::DictValue()
      .Set("records", std::move(records))
      .Set("unread", std::move(unread));
}

base::DictValue ClairSidebarRecords::Apply(const base::DictValue& changes) {
  // What it closes and removes isn't the user's doing.
  base::AutoReset<bool> applying(&applying_, true);
  base::DictValue result = Change(changes).Run();
  ClairSpaceTabs::FlushAll();
  return result;
}

NSData* ClairSidebarRecords::IconOf(const std::string& id) const {
  ClairPinStore* pins = ClairPinStore::Get();
  if (pins->Find(id)) {
    return pins->IconDataOf(id);
  }
  tabs::TabInterface* tab = TabWithRecordID(id);
  content::NavigationEntry* entry =
      tab ? tab->GetContents()->GetController().GetLastCommittedEntry()
          : nullptr;
  if (!entry || !entry->GetFavicon().valid ||
      entry->GetFavicon().image.IsEmpty()) {
    return nil;
  }
  scoped_refptr<base::RefCountedMemory> png =
      entry->GetFavicon().image.As1xPNGBytes();
  return png && png->size() > 0
             ? [NSData dataWithBytes:base::span(*png).data() length:png->size()]
             : nil;
}

void ClairSidebarRecords::BringTabsBack(base::OnceCallback<void(bool)> done) {
  (new TabsBack(std::move(done)))->Next();
}

bool ClairSidebarRecords::keeps_removals() const {
  return prefs_->GetBoolean(kKeepsSidebarRemovalsPref);
}

void ClairSidebarRecords::SetKeepsRemovals(bool keeps) {
  if (keeps == keeps_removals()) {
    return;
  }
  prefs_->SetBoolean(kKeepsSidebarRemovalsPref, keeps);
  prefs_->ClearPref(kSidebarRemovalsPref);
}

std::vector<std::string> ClairSidebarRecords::Removals() const {
  std::vector<std::string> ids;
  for (const base::Value& value : prefs_->GetList(kSidebarRemovalsPref)) {
    if (value.is_string()) {
      ids.push_back(value.GetString());
    }
  }
  return ids;
}

void ClairSidebarRecords::ForgetRemovals(const std::set<std::string>& ids) {
  ScopedListPrefUpdate update(prefs_, kSidebarRemovalsPref);
  update->EraseIf([&](const base::Value& value) {
    return !value.is_string() || ids.contains(value.GetString());
  });
}

void ClairSidebarRecords::Removed(const std::string& id) {
  if (id.empty() || applying_) {
    return;
  }
  if (keeps_removals() &&
      !prefs_->GetList(kSidebarRemovalsPref).contains(id)) {
    ScopedListPrefUpdate(prefs_, kSidebarRemovalsPref)->Append(id);
  }
  Changed();
}

void ClairSidebarRecords::SavedItems(const std::set<std::string>& before,
                                     const std::set<std::string>& after) {
  for (const std::string& id : before) {
    if (!after.contains(id)) {
      Removed(id);
    }
  }
  Changed();
}

void ClairSidebarRecords::Changed() {
  if (notify_posted_) {
    return;
  }
  notify_posted_ = true;
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(&ClairSidebarRecords::Notify,
                                weak_factory_.GetWeakPtr()));
}

void ClairSidebarRecords::Notify() {
  notify_posted_ = false;
  NotifySidebarRecords();
}

}  // namespace clair
