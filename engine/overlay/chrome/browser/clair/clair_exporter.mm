// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_exporter.h"

#import <AppKit/AppKit.h>

#include <algorithm>
#include <map>
#include <memory>
#include <set>
#include <string_view>
#include <utility>

#include "base/apple/foundation_util.h"
#include "base/callback_list.h"
#include "base/containers/span.h"
#include "base/files/file.h"
#include "base/files/file_util.h"
#include "base/functional/bind.h"
#include "base/json/json_writer.h"
#include "base/logging.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/ref_counted_memory.h"
#include "base/memory/weak_ptr.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/utf_string_conversions.h"
#include "base/task/cancelable_task_tracker.h"
#include "base/task/sequenced_task_runner.h"
#include "base/task/thread_pool.h"
#include "base/time/time.h"
#include "base/timer/timer.h"
#include "base/values.h"
#include "chrome/browser/bookmarks/bookmark_model_factory.h"
#include "chrome/browser/clair/clair_importer.h"
#include "chrome/browser/clair/clair_link_rule_store.h"
#import "chrome/browser/clair/clair_pin_store.h"
#include "chrome/browser/clair/clair_profiles.h"
#include "chrome/browser/clair/clair_space_store.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#import "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_peek_session.h"
#include "chrome/browser/clair/window/clair_space_session.h"
#include "chrome/browser/clair/window/clair_splits.h"
#include "chrome/browser/clair/window/clair_window_group.h"
#include "chrome/browser/favicon/favicon_service_factory.h"
#include "chrome/browser/history/history_service_factory.h"
#include "chrome/browser/profiles/keep_alive/profile_keep_alive_types.h"
#include "chrome/browser/profiles/keep_alive/scoped_profile_keep_alive.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/sessions/session_restore.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/toolbar/toolbar_actions_model.h"
#include "components/bookmarks/browser/bookmark_model.h"
#include "components/bookmarks/browser/bookmark_model_load_waiter.h"
#include "components/bookmarks/browser/bookmark_node.h"
#include "components/favicon/core/favicon_service.h"
#include "components/favicon_base/favicon_types.h"
#include "components/history/core/browser/history_backend.h"
#include "components/history/core/browser/history_database.h"
#include "components/history/core/browser/history_db_task.h"
#include "components/history/core/browser/history_service.h"
#include "components/history/core/browser/history_types.h"
#include "components/history/core/browser/url_row.h"
#include "components/keyed_service/core/service_access_type.h"
#include "components/tabs/public/tab_interface.h"
#include "content/public/browser/web_contents.h"
#include "extensions/browser/extension_registry.h"
#include "extensions/common/extension.h"
#include "extensions/common/extension_set.h"
#include "extensions/common/manifest.h"
#include "extensions/common/mojom/manifest.mojom-shared.h"
#include "url/gurl.h"

namespace clair {

namespace {

// Steps per profile: its tabs, bookmarks, history and icons.
constexpr int kStepsPerProfile = 4;
// How long an export may get no further before it fails. The dialog has no
// button meanwhile, and what it waits for, such as a session restore, may
// never say that it's over.
constexpr base::TimeDelta kStallLimit = base::Minutes(1);
// The largest icon an import keeps, in pixels.
constexpr int kMaxIconSize = ClairPinStore::kMaxIconSize;

// A tab as an import plan has it.
base::DictValue TabDict(const GURL& url,
                        std::string_view title,
                        const TabLook& look) {
  base::DictValue tab =
      base::DictValue().Set("url", url.spec()).Set("title", title);
  if (!look.name.empty()) {
    tab.Set("name", look.name);
  }
  if (!look.icon.empty()) {
    tab.Set("icon", look.icon);
  }
  return tab;
}

base::DictValue SplitDict(base::ListValue panes,
                          double ratio,
                          const std::string& name) {
  base::DictValue split =
      base::DictValue().Set("panes", std::move(panes)).Set("ratio", ratio);
  if (!name.empty()) {
    split.Set("name", name);
  }
  return base::DictValue().Set("split", std::move(split));
}

base::ListValue BookmarksIn(const bookmarks::BookmarkNode* folder,
                            std::set<GURL>& pages) {
  base::ListValue list;
  if (!folder) {
    return list;
  }
  for (const auto& child : folder->children()) {
    const std::string title = base::UTF16ToUTF8(child->GetTitle());
    if (child->is_folder()) {
      list.Append(base::DictValue().Set(
          "folder", base::DictValue().Set("name", title).Set(
                        "children", BookmarksIn(child.get(), pages))));
    } else if (child->is_url()) {
      pages.insert(child->url());
      list.Append(base::DictValue().Set(
          "bookmark", base::DictValue()
                          .Set("title", title)
                          .Set("url", child->url().spec())));
    }
  }
  return list;
}

// The Chrome Web Store's extensions, as the import offers them: neither a
// theme nor an app.
base::ListValue ExtensionsOf(Profile* profile) {
  base::ListValue list;
  extensions::ExtensionRegistry* registry =
      extensions::ExtensionRegistry::Get(profile);
  ToolbarActionsModel* actions = ToolbarActionsModel::Get(profile);
  std::map<std::string, scoped_refptr<const extensions::Extension>> installed;
  for (const auto& extension : registry->GenerateInstalledExtensionsSet()) {
    if (extension->location() == extensions::mojom::ManifestLocation::kInternal &&
        extension->from_webstore() && !extension->is_theme() &&
        !extension->is_app()) {
      installed[extension->id()] = extension;
    }
  }
  for (const auto& [id, extension] : installed) {
    base::DictValue entry =
        base::DictValue()
            .Set("id", id)
            .Set("name", extension->name())
            .Set("enabled", !registry->disabled_extensions().Contains(id))
            .Set("pinned", actions && actions->HasAction(id) &&
                               actions->IsActionPinned(id));
    // The import installs without a prompt only what asks for no more than
    // this.
    if (std::optional<std::string> manifest =
            base::WriteJson(*extension->manifest()->value())) {
      entry.Set("manifest", *manifest);
    }
    list.Append(std::move(entry));
  }
  return list;
}

// --- Files, on a blocking sequence ---

// Makes a profile's folder, unless the export has failed meanwhile and ClairUI
// has removed the folder it goes in.
bool MakeProfileFolder(const base::FilePath& folder) {
  return base::DirectoryExists(folder.DirName()) &&
         base::CreateDirectory(folder);
}

// Writes `text` to a new file at `path` that only the user can read, as every
// file base::File creates is.
bool WritePrivateFile(const base::FilePath& path,
                      base::span<const uint8_t> bytes) {
  base::File file(path,
                  base::File::FLAG_CREATE_ALWAYS | base::File::FLAG_WRITE);
  return file.IsValid() && file.WriteAndCheck(0, bytes);
}

// The visible pages as Safari's `History.json` has them, which the import
// reads: `history[]` with `url`, `title`, `time_usec` (microseconds since 1970)
// and `visit_count`. Written page by page, since a history can be long.
bool WriteHistory(const base::FilePath& path, history::URLRows rows) {
  base::File file(path,
                  base::File::FLAG_CREATE_ALWAYS | base::File::FLAG_WRITE);
  if (!file.IsValid()) {
    return false;
  }
  std::string text = "{\"history\":[";
  bool first = true;
  for (const history::URLRow& row : rows) {
    const std::optional<std::string> entry = base::WriteJson(
        base::DictValue()
            .Set("url", row.url().spec())
            .Set("title", base::UTF16ToUTF8(row.title()))
            // A double, since a JSON integer here has 32 bits.
            .Set("time_usec",
                 static_cast<double>(
                     (row.last_visit() - base::Time::UnixEpoch())
                         .InMicroseconds()))
            .Set("visit_count", std::max(1, row.visit_count())));
    if (!entry) {
      continue;
    }
    if (!first) {
      text += ",\n";
    }
    first = false;
    text += *entry;
    if (text.size() > 1024 * 1024) {
      if (!file.WriteAtCurrentPosAndCheck(base::as_byte_span(text))) {
        return false;
      }
      text.clear();
    }
  }
  text += "]}";
  return file.WriteAtCurrentPosAndCheck(base::as_byte_span(text));
}

struct ExportIcon {
  // The icon's own address, or empty for one only a pin keeps.
  GURL url;
  std::set<GURL> pages;
  std::vector<uint8_t> png;
};

// `icons.json`, which lists each icon's file, address and pages, and the files
// in `icons/`, as ReadIconFiles in the importer reads them.
bool WriteIcons(const base::FilePath& folder, std::vector<ExportIcon> icons) {
  const base::FilePath files = folder.Append("icons");
  if (!MakeProfileFolder(folder) || !base::CreateDirectory(files)) {
    return false;
  }
  base::ListValue list;
  int number = 0;
  for (const ExportIcon& icon : icons) {
    const std::string name = base::NumberToString(++number) + ".png";
    if (!WritePrivateFile(files.Append(name), icon.png)) {
      return false;
    }
    base::ListValue pages;
    for (const GURL& page : icon.pages) {
      pages.Append(page.spec());
    }
    base::DictValue entry =
        base::DictValue().Set("file", name).Set("pages", std::move(pages));
    if (icon.url.is_valid()) {
      entry.Set("url", icon.url.spec());
    }
    list.Append(std::move(entry));
  }
  const std::optional<std::string> json =
      base::WriteJson(base::DictValue().Set("icons", std::move(list)));
  return json && WritePrivateFile(folder.Append("icons.json"),
                                  base::as_byte_span(*json));
}

// --- History, on the history thread ---

// The profile's visible pages, or nullopt when the database can't be read.
class ReadHistoryTask : public history::HistoryDBTask {
 public:
  using Done = base::OnceCallback<void(std::optional<history::URLRows>)>;

  explicit ReadHistoryTask(Done done) : done_(std::move(done)) {}

  bool RunOnDBThread(history::HistoryBackend* backend,
                     history::HistoryDatabase* db) override {
    history::URLDatabase::URLEnumerator pages;
    if (!db || !db->InitURLEnumeratorForEverything(&pages)) {
      return true;
    }
    rows_.emplace();
    history::URLRow row;
    while (pages.GetNextURL(&row)) {
      if (!row.hidden() && !row.last_visit().is_null() &&
          row.url().is_valid()) {
        rows_->push_back(row);
      }
    }
    return true;
  }

  void DoneRunOnMainThread() override {
    std::move(done_).Run(std::move(rows_));
  }

 private:
  std::optional<history::URLRows> rows_;
  Done done_;
};

class ClairExport;
ClairExport* g_export = nullptr;

// One export: its profiles one after another, each through its steps. It
// deletes itself when done.
class ClairExport {
 public:
  ClairExport(std::vector<std::string> profiles,
              bool include_history,
              const base::FilePath& folder,
              base::RepeatingCallback<void(double, const std::string&)> progress,
              base::OnceCallback<void(std::optional<std::string>,
                                      ExportFailure)> done)
      : profiles_(std::move(profiles)),
        include_history_(include_history),
        folder_(folder),
        progress_(std::move(progress)),
        done_(std::move(done)),
        blocking_(base::ThreadPool::CreateSequencedTaskRunner(
            {base::MayBlock(), base::TaskPriority::USER_VISIBLE,
             base::TaskShutdownBehavior::SKIP_ON_SHUTDOWN})) {}

  void Start() { NextProfile(); }

 private:
  // It got further: the time it may wait starts again.
  void Moved() {
    stall_.Start(FROM_HERE, kStallLimit,
                 base::BindOnce(&ClairExport::Stalled, base::Unretained(this)));
  }

  void Stalled() { Fail("it got no further"); }

  void Report(const std::string& phase) {
    Moved();
    progress_.Run(static_cast<double>(steps_done_) /
                      static_cast<double>(profiles_.size() * kStepsPerProfile),
                  phase);
  }

  base::FilePath ProfileFolder() const {
    return folder_.Append(base::NumberToString(index_));
  }

  // --- The profile and its tabs ---

  void NextProfile() {
    if (index_ >= profiles_.size()) {
      Finish();
      return;
    }
    problem_ = "profile";
    Report("sidebar");
    profile_dict_ = base::DictValue();
    pages_.clear();
    pin_pages_.clear();
    icons_.clear();
    const std::string& id = profiles_[index_];
    // The dialog shows on a window, so there's a group; without one, or with a
    // profile that doesn't load, its Today tabs can't be known.
    ClairWindowGroup* group = ClairWindowGroup::MostRecentlyActive(nullptr);
    if (!group || !ClairProfiles::Get()->Exists(id)) {
      Fail("a profile is gone, or no window is open");
      return;
    }
    group->EnsureMember(id, base::BindOnce(&ClairExport::HasMember,
                                           weak_factory_.GetWeakPtr()));
  }

  void HasMember(ClairBrowserWindow* member) {
    if (!member) {
      Fail("a profile didn't load");
      return;
    }
    profile_ = member->browser()->GetProfile();
    // Chromium unloads a profile with its last window, which the user may close
    // meanwhile.
    keep_alive_ = ScopedProfileKeepAlive::TryAcquire(
        profile_, ProfileKeepAliveOrigin::kSessionRestore);
    if (!keep_alive_) {
      Fail("a profile is unloading");
      return;
    }
    if (SessionRestore::IsRestoring(profile_)) {
      restored_ = SessionRestore::RegisterOnSessionRestoredCallback(
          base::BindRepeating(&ClairExport::SessionRestored,
                              weak_factory_.GetWeakPtr()));
      return;
    }
    ReadSidebar();
  }

  void SessionRestored(Profile* profile, int tab_count) {
    if (profile != profile_) {
      return;
    }
    // In a task of its own: the tab lists hear of it too, and put the tabs in
    // their places then.
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(&ClairExport::RestoreHeard,
                                  weak_factory_.GetWeakPtr()));
  }

  void RestoreHeard() {
    restored_ = {};
    ReadSidebar();
  }

  void ReadSidebar() {
    const std::string& id = profiles_[index_];
    profile_dict_.Set("id", id);
    for (const ClairProfiles::Info& info : ClairProfiles::Get()->List()) {
      if (info.id == id) {
        profile_dict_.Set("name", info.name);
      }
    }
    base::ListValue spaces;
    const std::vector<Space>& all = ClairSpaceStore::Get()->spaces();
    for (size_t i = 0; i < all.size(); ++i) {
      const Space& space = all[i];
      if (space.profile != id) {
        continue;
      }
      spaces_[space.id] = {id, static_cast<int>(spaces.size())};
      base::DictValue entry =
          base::DictValue()
              .Set("name", space.name)
              .Set("position", static_cast<int>(i))
              .Set("pinned", ItemsIn(PinContainer::OfSpace(space.id)))
              .Set("today", TodayIn(space.id));
      if (!space.icon.empty()) {
        entry.Set("icon", space.icon);
      }
      spaces.Append(std::move(entry));
    }
    profile_dict_.Set("spaces", std::move(spaces));
    profile_dict_.Set("favorites", ItemsIn(PinContainer::OfProfile(id)));
    profile_dict_.Set("extensions", ExtensionsOf(profile_));
    ++steps_done_;
    LoadBookmarks();
  }

  base::DictValue PinDict(const Pin& pin) {
    pages_.insert(pin.url);
    pin_pages_.emplace(pin.url, pin.id);
    return TabDict(pin.url, pin.title, pin.look);
  }

  // A pinned section's, a folder's or the favorites' items, in order.
  base::ListValue ItemsIn(const PinContainer& container) {
    ClairPinStore* store = ClairPinStore::Get();
    base::ListValue items;
    for (const std::string& id : store->ChildrenOf(container)) {
      if (const Folder* folder = store->FindFolder(id)) {
        items.Append(base::DictValue().Set(
            "folder", base::DictValue()
                          .Set("name", folder->name)
                          .Set("children", ItemsIn(folder->Contents()))));
      } else if (const PinnedSplit* split = store->FindSplit(id)) {
        base::ListValue panes;
        for (const Pin* pin : store->PinsOfSplit(id)) {
          panes.Append(PinDict(*pin));
        }
        items.Append(SplitDict(std::move(panes), split->ratio, split->name));
      } else if (const Pin* pin = store->Find(id)) {
        items.Append(base::DictValue().Set("tab", PinDict(*pin)));
      }
    }
    return items;
  }

  static GURL URLOf(tabs::TabInterface* tab) {
    content::WebContents* contents = tab->GetContents();
    const GURL committed = contents->GetLastCommittedURL();
    return committed.is_empty() ? contents->GetVisibleURL() : committed;
  }

  // A Space's Today tabs, in order, without Peeks and new tab pages, which a
  // relaunch doesn't bring back either.
  base::ListValue TodayIn(const std::string& space) {
    ClairSpaceTabs* lists = ClairSpaceTabs::ForProfile(profile_);
    base::ListValue items;
    std::set<tabs::TabInterface*> listed;
    auto pane = [&](tabs::TabInterface* tab) {
      const GURL url = URLOf(tab);
      pages_.insert(url);
      return TabDict(url, base::UTF16ToUTF8(tab->GetContents()->GetTitle()),
                     lists->LookOf(tab));
    };
    auto is_kept = [](tabs::TabInterface* tab) {
      const GURL url = URLOf(tab);
      return url.is_valid() && !IsNewTabPageURL(url);
    };
    for (tabs::TabInterface* tab : lists->TabsIn(space)) {
      if (listed.contains(tab) || IsPeekTab(tab->GetContents())) {
        continue;
      }
      const std::vector<tabs::TabInterface*> panes = ClairSplits::PanesOf(tab);
      if (panes.size() == 2 && std::ranges::all_of(panes, is_kept)) {
        base::ListValue both;
        for (tabs::TabInterface* each : panes) {
          listed.insert(each);
          both.Append(pane(each));
        }
        items.Append(SplitDict(std::move(both), ClairSplits::RatioOf(tab),
                               lists->SplitNameOf(tab)));
      } else if (is_kept(tab)) {
        listed.insert(tab);
        items.Append(base::DictValue().Set("tab", pane(tab)));
      }
    }
    // What an import kept for a window that hasn't opened.
    for (base::Value& kept : KeptTodayItems(space)) {
      items.Append(std::move(kept));
    }
    return items;
  }

  // --- Bookmarks ---

  void LoadBookmarks() {
    problem_ = "bookmarks";
    Report("bookmarks");
    bookmarks::BookmarkModel* model =
        BookmarkModelFactory::GetForBrowserContext(profile_);
    if (!model) {
      Fail("a profile has no bookmarks");
      return;
    }
    bookmarks::ScheduleCallbackOnBookmarkModelLoad(
        *model, base::BindOnce(&ClairExport::ReadBookmarks,
                               weak_factory_.GetWeakPtr()));
  }

  // The bar's, then the other bookmarks, then the mobile ones, as one list, as
  // the import reads another browser's.
  void ReadBookmarks() {
    bookmarks::BookmarkModel* model =
        BookmarkModelFactory::GetForBrowserContext(profile_);
    base::ListValue all;
    for (const bookmarks::BookmarkNode* root :
         {model->bookmark_bar_node(), model->other_node(),
          model->mobile_node()}) {
      for (base::Value& item : BookmarksIn(root, pages_)) {
        all.Append(std::move(item));
      }
    }
    profile_dict_.Set("bookmarks", std::move(all));
    ++steps_done_;
    ReadHistory();
  }

  // --- History ---

  void ReadHistory() {
    if (!include_history_) {
      ++steps_done_;
      NextIcons();
      return;
    }
    problem_ = "history";
    Report("history");
    history::HistoryService* service = HistoryServiceFactory::GetForProfile(
        profile_, ServiceAccessType::EXPLICIT_ACCESS);
    if (!service) {
      Fail("a profile has no history service");
      return;
    }
    service->ScheduleDBTask(
        FROM_HERE,
        std::make_unique<ReadHistoryTask>(base::BindOnce(
            &ClairExport::HistoryRead, weak_factory_.GetWeakPtr())),
        &tracker_);
  }

  void HistoryRead(std::optional<history::URLRows> rows) {
    if (!rows) {
      Fail("a history couldn't be read");
      return;
    }
    problem_ = "disk";
    Moved();
    const base::FilePath folder = ProfileFolder();
    const base::FilePath path = folder.Append("History.json");
    profile_dict_.Set("history", path.value());
    blocking_->PostTaskAndReplyWithResult(
        FROM_HERE,
        base::BindOnce(
            [](base::FilePath folder, base::FilePath path,
               history::URLRows rows) {
              return MakeProfileFolder(folder) &&
                     WriteHistory(path, std::move(rows));
            },
            folder, path, std::move(*rows)),
        base::BindOnce(&ClairExport::HistoryWritten,
                       weak_factory_.GetWeakPtr()));
  }

  void HistoryWritten(bool written) {
    if (!written) {
      Fail("a history couldn't be written");
      return;
    }
    ++steps_done_;
    NextIcons();
  }

  // --- Icons ---

  void NextIcons() {
    problem_ = "profile";
    Report("favicons");
    pending_pages_.assign(pages_.begin(), pages_.end());
    NextIcon();
  }

  // One page's icon at a time: the largest Chromium has, or its picture at the
  // largest size an import keeps when that's larger. A page without one is left
  // out.
  void NextIcon() {
    favicon::FaviconService* service = FaviconServiceFactory::GetForProfile(
        profile_, ServiceAccessType::EXPLICIT_ACCESS);
    if (pending_pages_.empty() || !service) {
      WriteProfileIcons();
      return;
    }
    RequestIcon(service, /*size=*/0);
  }

  void RequestIcon(favicon::FaviconService* service, int size) {
    service->GetRawFaviconForPageURL(
        pending_pages_.back(), {favicon_base::IconType::kFavicon}, size,
        /*fallback_to_host=*/false,
        base::BindOnce(&ClairExport::IconRead, weak_factory_.GetWeakPtr()),
        &tracker_);
  }

  void IconRead(const favicon_base::FaviconRawBitmapResult& result) {
    Moved();
    const GURL page = pending_pages_.back();
    if (result.is_valid() && (result.pixel_size.width() > kMaxIconSize ||
                              result.pixel_size.height() > kMaxIconSize)) {
      if (favicon::FaviconService* service =
              FaviconServiceFactory::GetForProfile(
                  profile_, ServiceAccessType::EXPLICIT_ACCESS)) {
        RequestIcon(service, kMaxIconSize);
        return;
      }
    }
    if (result.is_valid()) {
      ExportIcon& icon = icons_[result.icon_url.spec()];
      icon.url = result.icon_url;
      icon.pages.insert(page);
      if (icon.png.empty()) {
        const auto bytes = base::span(*result.bitmap_data);
        icon.png.assign(bytes.begin(), bytes.end());
      }
    } else if (auto pin = pin_pages_.find(page); pin != pin_pages_.end()) {
      // A pin keeps its icon once its page has left the history.
      if (NSData* png = ClairPinStore::Get()->IconDataOf(pin->second)) {
        ExportIcon& icon = icons_["pin " + pin->second];
        icon.pages.insert(page);
        const auto bytes = base::apple::NSDataToSpan(png);
        icon.png.assign(bytes.begin(), bytes.end());
      }
    }
    pending_pages_.pop_back();
    NextIcon();
  }

  void WriteProfileIcons() {
    problem_ = "disk";
    Moved();
    std::vector<ExportIcon> icons;
    for (auto& [key, icon] : icons_) {
      icons.push_back(std::move(icon));
    }
    const base::FilePath folder = ProfileFolder();
    profile_dict_.Set("iconFiles", folder.value());
    blocking_->PostTaskAndReplyWithResult(
        FROM_HERE, base::BindOnce(&WriteIcons, folder, std::move(icons)),
        base::BindOnce(&ClairExport::IconsWritten,
                       weak_factory_.GetWeakPtr()));
  }

  void IconsWritten(bool written) {
    if (!written) {
      Fail("the icons couldn't be written");
      return;
    }
    ++steps_done_;
    profile_dicts_.Append(std::move(profile_dict_));
    profile_ = nullptr;
    keep_alive_.reset();
    ++index_;
    NextProfile();
  }

  // --- The end ---

  // The rules opening links in the exported Spaces, in Clair's order, each
  // naming its Space by its profile and its index there.
  base::ListValue LinkRules() const {
    base::ListValue rules;
    for (const LinkRule& rule : ClairLinkRuleStore::Get()->rules()) {
      auto space = spaces_.find(rule.space);
      if (space == spaces_.end()) {
        continue;
      }
      std::string_view match;
      switch (rule.match) {
        case LinkRuleMatch::kContains:
          match = "contains";
          break;
        case LinkRuleMatch::kPrefix:
          match = "prefix";
          break;
        case LinkRuleMatch::kDomain:
          match = "domain";
          break;
      }
      rules.Append(base::DictValue()
                       .Set("match", match)
                       .Set("text", rule.text)
                       .Set("profile", space->second.first)
                       .Set("space", space->second.second));
    }
    return rules;
  }

  void Finish() {
    progress_.Run(1, "favicons");
    End(base::WriteJson(base::DictValue()
                            .Set("version", 1)
                            .Set("profiles", std::move(profile_dicts_))
                            .Set("linkRules", LinkRules())));
  }

  void Fail(std::string_view reason) {
    LOG(ERROR) << "Clair export: " << reason << " (" << problem_ << ")";
    // A write may still be running, or waiting to: after it, nothing of it is
    // left. ClairUI removes the folder above, unless what was being written
    // kept it from doing so.
    blocking_->PostTask(FROM_HERE, base::BindOnce(
                                       [](base::FilePath folder) {
                                         base::DeletePathRecursively(folder);
                                         // Only when it's empty.
                                         base::DeleteFile(folder.DirName());
                                       },
                                       folder_));
    ExportFailure failure{.problem = problem_};
    if (index_ < profiles_.size()) {
      failure.profile = profiles_[index_];
    }
    End(std::nullopt, std::move(failure));
  }

  void End(std::optional<std::string> snapshot, ExportFailure failure = {}) {
    auto done = std::move(done_);
    g_export = nullptr;
    delete this;
    std::move(done).Run(std::move(snapshot), std::move(failure));
  }

  const std::vector<std::string> profiles_;
  const bool include_history_;
  const base::FilePath folder_;
  base::RepeatingCallback<void(double, const std::string&)> progress_;
  base::OnceCallback<void(std::optional<std::string>, ExportFailure)> done_;
  scoped_refptr<base::SequencedTaskRunner> blocking_;
  int steps_done_ = 0;
  base::OneShotTimer stall_;
  // What a failure now would be about, as ExportFailure names it.
  std::string problem_;
  base::ListValue profile_dicts_;
  // Every exported Space's profile, and its index among that profile's.
  std::map<std::string, std::pair<std::string, int>> spaces_;

  // The profile being read.
  size_t index_ = 0;
  // Before the profile, which it keeps loaded until the next one's turn.
  std::unique_ptr<ScopedProfileKeepAlive> keep_alive_;
  raw_ptr<Profile> profile_ = nullptr;
  base::DictValue profile_dict_;
  base::CallbackListSubscription restored_;
  // The pages whose icons the export holds, and the pins among them.
  std::set<GURL> pages_;
  std::map<GURL, std::string> pin_pages_;
  std::vector<GURL> pending_pages_;
  // By the icon's address, or its pin.
  std::map<std::string, ExportIcon> icons_;
  base::CancelableTaskTracker tracker_;
  base::WeakPtrFactory<ClairExport> weak_factory_{this};
};

}  // namespace

void MakeExportSnapshot(
    std::vector<std::string> profiles,
    bool include_history,
    const base::FilePath& folder,
    base::RepeatingCallback<void(double, const std::string&)> progress,
    base::OnceCallback<void(std::optional<std::string>, ExportFailure)> done) {
  if (g_export || profiles.empty() || folder.empty()) {
    LOG(ERROR) << "Clair export: "
               << (g_export ? "another export is running" : "nothing to export");
    std::move(done).Run(std::nullopt, ExportFailure());
    return;
  }
  g_export = new ClairExport(std::move(profiles), include_history, folder,
                             std::move(progress), std::move(done));
  g_export->Start();
}

}  // namespace clair
