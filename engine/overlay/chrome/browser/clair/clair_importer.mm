// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_importer.h"

#import <AppKit/AppKit.h>

#include <algorithm>
#include <cstdlib>
#include <limits>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "base/apple/foundation_util.h"
#include "base/files/file_enumerator.h"
#include "base/files/file_path.h"
#include "base/files/file_util.h"
#include "base/functional/bind.h"
#include "base/json/json_reader.h"
#include "base/json/json_writer.h"
#include "base/logging.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/weak_ptr.h"
#include "base/no_destructor.h"
#include "base/scoped_observation.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/string_util.h"
#include "base/strings/utf_string_conversions.h"
#include "base/task/cancelable_task_tracker.h"
#include "base/task/sequenced_task_runner.h"
#include "base/task/thread_pool.h"
#include "base/time/time.h"
#include "base/values.h"
#include "chrome/browser/bookmarks/bookmark_merged_surface_service.h"
#include "chrome/browser/bookmarks/bookmark_merged_surface_service_factory.h"
#include "chrome/browser/bookmarks/bookmark_merged_surface_service_observer.h"
#include "chrome/browser/bookmarks/bookmark_model_factory.h"
#include "chrome/browser/bookmarks/bookmark_parent_folder.h"
#include "chrome/browser/browser_process.h"
#import "chrome/browser/clair/clair_pin_store.h"
#include "chrome/browser/clair/clair_link_rule_store.h"
#include "chrome/browser/clair/clair_onboarding.h"
#include "chrome/browser/clair/clair_profiles.h"
#include "chrome/browser/clair/clair_space_store.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#import "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_splits.h"
#include "chrome/browser/clair/window/clair_window_group.h"
#include "chrome/browser/history/history_service_factory.h"
#include "chrome/browser/importer/profile_writer.h"
#include "chrome/browser/lifetime/browser_shutdown.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/sessions/session_service.h"
#include "chrome/browser/sessions/session_service_factory.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "chrome/browser/ui/toolbar/toolbar_actions_model.h"
#include "components/bookmarks/browser/base_bookmark_model_observer.h"
#include "components/bookmarks/browser/bookmark_model.h"
#include "components/bookmarks/browser/bookmark_node.h"
#include "components/favicon_base/favicon_usage_data.h"
#include "components/history/core/browser/history_backend.h"
#include "components/history/core/browser/history_database.h"
#include "components/history/core/browser/history_db_task.h"
#include "components/history/core/browser/history_service.h"
#include "components/history/core/browser/history_types.h"
#include "components/history/core/browser/url_row.h"
#include "components/keyed_service/core/service_access_type.h"
#include "components/prefs/pref_registry_simple.h"
#include "components/prefs/pref_service.h"
#include "components/sessions/core/command_storage_backend.h"
#include "components/sessions/core/command_storage_manager.h"
#include "components/sessions/core/command_storage_read_status.h"
#include "components/sessions/core/session_service_commands.h"
#include "components/sessions/core/session_types.h"
#include "components/tabs/public/tab_interface.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/navigation_entry.h"
#include "content/public/browser/navigation_entry_restore_context.h"
#include "content/public/browser/restore_type.h"
#include "content/public/browser/web_contents.h"
#include "content/public/common/referrer.h"
#include "extensions/browser/disable_reason.h"
#include "extensions/browser/extension_registrar.h"
#include "extensions/browser/extension_registry.h"
#include "extensions/browser/install_approval.h"
#include "extensions/browser/webstore_installer.h"
#include "sql/database.h"
#include "sql/statement.h"
#include "third_party/blink/public/common/page_state/page_state.h"
#include "third_party/skia/include/core/SkBitmap.h"
#include "ui/base/page_transition_types.h"
#include "ui/gfx/codec/png_codec.h"
#include "url/gurl.h"

namespace clair {

namespace {

// The private folders ClairUI makes, in the temporary directory.
constexpr char kFolderPrefix[] = "clair-import-";
// Pages written per batch.
constexpr size_t kHistoryBatchSize = 1000;
// The largest icon a pin keeps (ClairPinStore::kMaxIconSize).
constexpr int kMaxPinIconSize = 64;

// --- The plan ---

struct PlanTab {
  GURL url;
  std::string title;
  // Its custom name and icon.
  TabLook look;
};

struct PlanItem {
  enum class Kind { kTab, kSplit, kFolder };
  Kind kind = Kind::kTab;
  PlanTab tab;
  // A split's panes, leading first, and the leading pane's share.
  std::vector<PlanTab> panes;
  double ratio = 0.5;
  // A folder's or a split's name, and a folder's items.
  std::string name;
  std::vector<PlanItem> children;
};

struct PlanBookmark {
  bool is_folder = false;
  std::string title;
  GURL url;
  std::vector<PlanBookmark> children;
};

struct PlanSpace {
  std::string name;
  std::string icon;
  std::vector<PlanItem> pinned;
  std::vector<PlanItem> today;
  // Its place among the source's Spaces, whichever profiles they use, or
  // nullopt when the plan's order is all there is.
  std::optional<int> position;
};

struct PlanExtension {
  std::string id;
  std::string name;
  bool enabled = true;
  bool pinned = false;
  // Whether it installs only when the store's extension of that ID has this
  // name, the one the user was shown.
  bool checks_name = false;
  std::optional<base::DictValue> manifest;
};

struct PlanProfile {
  // The source's key for it, which a link rule names.
  std::string source_key;
  std::string source_name;
  // Exactly one is set: a profile's ID, or the name of the profile to import
  // into, created when no profile has it.
  std::string existing;
  std::string new_name;
  std::vector<PlanSpace> spaces;
  std::vector<PlanItem> favorites;
  std::optional<std::vector<PlanBookmark>> bookmarks;
  base::FilePath history_db;
  base::FilePath safari_history;
  base::FilePath favicons_db;
  // The folder holding a Clair export's `icons.json` and its files.
  base::FilePath icon_files;
  base::FilePath sessions;
  std::string session_space;
  std::vector<PlanExtension> extensions;
};

// A rule opening links in a Space of the plan.
struct PlanLinkRule {
  LinkRuleMatch match = LinkRuleMatch::kContains;
  std::string text;
  // A PlanProfile's source_key, and the name its Space came over with.
  std::string profile;
  std::string space;
};

struct Plan {
  std::string source;
  base::FilePath folder;
  std::vector<PlanProfile> profiles;
  // In the source's order, app-wide.
  std::vector<PlanLinkRule> link_rules;
};

std::string StringOf(const base::DictValue& dict, std::string_view key) {
  const std::string* value = dict.FindString(key);
  return value ? *value : std::string();
}

PlanTab ParseTab(const base::DictValue& dict) {
  return {GURL(StringOf(dict, "url")), StringOf(dict, "title"),
          {.name = StringOf(dict, "name"),
           .icon = ClairSpaceStore::CleanIcon(StringOf(dict, "icon"))}};
}

std::vector<PlanItem> ParseItems(const base::ListValue* list) {
  std::vector<PlanItem> items;
  if (!list) {
    return items;
  }
  for (const base::Value& value : *list) {
    const base::DictValue* dict = value.GetIfDict();
    if (!dict) {
      continue;
    }
    PlanItem item;
    if (const base::DictValue* tab = dict->FindDict("tab")) {
      item.kind = PlanItem::Kind::kTab;
      item.tab = ParseTab(*tab);
    } else if (const base::DictValue* split = dict->FindDict("split")) {
      item.kind = PlanItem::Kind::kSplit;
      item.name = StringOf(*split, "name");
      if (const base::ListValue* panes = split->FindList("panes")) {
        for (const base::Value& pane : *panes) {
          if (pane.is_dict()) {
            item.panes.push_back(ParseTab(pane.GetDict()));
          }
        }
      }
      item.ratio = split->FindDouble("ratio").value_or(0.5);
    } else if (const base::DictValue* folder = dict->FindDict("folder")) {
      item.kind = PlanItem::Kind::kFolder;
      item.name = StringOf(*folder, "name");
      item.children = ParseItems(folder->FindList("children"));
    } else {
      continue;
    }
    items.push_back(std::move(item));
  }
  return items;
}

std::vector<PlanBookmark> ParseBookmarks(const base::ListValue& list) {
  std::vector<PlanBookmark> bookmarks;
  for (const base::Value& value : list) {
    const base::DictValue* dict = value.GetIfDict();
    if (!dict) {
      continue;
    }
    PlanBookmark bookmark;
    if (const base::DictValue* url = dict->FindDict("bookmark")) {
      bookmark.title = StringOf(*url, "title");
      bookmark.url = GURL(StringOf(*url, "url"));
    } else if (const base::DictValue* folder = dict->FindDict("folder")) {
      bookmark.is_folder = true;
      bookmark.title = StringOf(*folder, "name");
      if (const base::ListValue* children = folder->FindList("children")) {
        bookmark.children = ParseBookmarks(*children);
      }
    } else {
      continue;
    }
    bookmarks.push_back(std::move(bookmark));
  }
  return bookmarks;
}

base::FilePath PathOf(const base::DictValue* dict, std::string_view key) {
  if (!dict) {
    return base::FilePath();
  }
  const std::string value = StringOf(*dict, key);
  return value.empty() ? base::FilePath() : base::FilePath(value);
}

std::optional<Plan> ParsePlan(const std::string& json) {
  std::optional<base::DictValue> root =
      base::JSONReader::ReadDict(json, base::JSON_PARSE_RFC);
  if (!root || root->FindInt("version").value_or(0) != 1) {
    return std::nullopt;
  }
  Plan plan;
  plan.source = StringOf(*root, "source");
  plan.folder = PathOf(&*root, "folder");
  const base::ListValue* profiles = root->FindList("profiles");
  if (!profiles) {
    return std::nullopt;
  }
  for (const base::Value& value : *profiles) {
    const base::DictValue* dict = value.GetIfDict();
    const base::DictValue* destination =
        dict ? dict->FindDict("destination") : nullptr;
    if (!destination) {
      continue;
    }
    PlanProfile profile;
    profile.source_key = StringOf(*dict, "sourceKey");
    profile.source_name = StringOf(*dict, "sourceName");
    profile.existing = StringOf(*destination, "profile");
    profile.new_name = StringOf(*destination, "named");
    if (profile.existing.empty() == profile.new_name.empty()) {
      continue;
    }
    if (const base::ListValue* spaces = dict->FindList("spaces")) {
      for (const base::Value& space_value : *spaces) {
        const base::DictValue* space = space_value.GetIfDict();
        if (!space) {
          continue;
        }
        profile.spaces.push_back({StringOf(*space, "name"),
                                  StringOf(*space, "icon"),
                                  ParseItems(space->FindList("pinned")),
                                  ParseItems(space->FindList("today")),
                                  space->FindInt("position")});
      }
    }
    profile.favorites = ParseItems(dict->FindList("favorites"));
    if (const base::ListValue* bookmarks = dict->FindList("bookmarks")) {
      profile.bookmarks = ParseBookmarks(*bookmarks);
    }
    const base::DictValue* history = dict->FindDict("history");
    profile.history_db = PathOf(history, "chromiumDB");
    profile.safari_history = PathOf(history, "safariJSON");
    const base::DictValue* favicons = dict->FindDict("favicons");
    profile.favicons_db = PathOf(favicons, "chromiumDB");
    profile.icon_files = PathOf(favicons, "iconFiles");
    if (const base::DictValue* session = dict->FindDict("session")) {
      profile.sessions = PathOf(session, "chromiumSessions");
      profile.session_space = StringOf(*session, "space");
    }
    if (const base::ListValue* extensions = dict->FindList("extensions")) {
      for (const base::Value& extension_value : *extensions) {
        const base::DictValue* extension = extension_value.GetIfDict();
        if (!extension) {
          continue;
        }
        PlanExtension planned;
        planned.id = StringOf(*extension, "id");
        planned.name = StringOf(*extension, "name");
        planned.enabled = extension->FindBool("enabled").value_or(true);
        planned.pinned = extension->FindBool("pinned").value_or(false);
        planned.checks_name =
            extension->FindBool("checksName").value_or(false);
        if (const std::string* manifest = extension->FindString("manifest")) {
          planned.manifest =
              base::JSONReader::ReadDict(*manifest, base::JSON_PARSE_RFC);
        }
        if (!planned.id.empty()) {
          profile.extensions.push_back(std::move(planned));
        }
      }
    }
    plan.profiles.push_back(std::move(profile));
  }
  if (const base::ListValue* rules = root->FindList("linkRules")) {
    for (const base::Value& value : *rules) {
      const base::DictValue* rule = value.GetIfDict();
      if (!rule) {
        continue;
      }
      const std::string match = StringOf(*rule, "match");
      PlanLinkRule planned;
      if (match == "contains") {
        planned.match = LinkRuleMatch::kContains;
      } else if (match == "prefix") {
        planned.match = LinkRuleMatch::kPrefix;
      } else if (match == "domain") {
        planned.match = LinkRuleMatch::kDomain;
      } else {
        continue;
      }
      planned.text = StringOf(*rule, "text");
      planned.profile = StringOf(*rule, "profile");
      planned.space = StringOf(*rule, "space");
      plan.link_rules.push_back(std::move(planned));
    }
  }
  return plan;
}

// --- The summary ---

struct Counts {
  int spaces = 0;
  int favorites = 0;
  int pinned_tabs = 0;
  int today_tabs = 0;
  int bookmarks = 0;
  int history = 0;
  int extensions = 0;
  int link_rules = 0;

  base::DictValue ToDict() const {
    return base::DictValue()
        .Set("spaces", spaces)
        .Set("favorites", favorites)
        .Set("pinnedTabs", pinned_tabs)
        .Set("todayTabs", today_tabs)
        .Set("bookmarks", bookmarks)
        .Set("history", history)
        .Set("extensions", extensions)
        .Set("linkRules", link_rules);
  }
};

struct Skipped {
  std::string reason;
  std::string name;
  // The kind of item, as ClairUI's ImportItemKind names it, or "icons"; empty
  // for a whole profile or import.
  std::string kind;
  // The source profile's name, or empty for the whole import.
  std::string profile;
};

struct Summary {
  Counts imported;
  Counts already;
  std::vector<Skipped> skipped;

  std::string ToJSON() const {
    base::ListValue list;
    for (const Skipped& skip : skipped) {
      base::DictValue entry = base::DictValue()
                                  .Set("reason", skip.reason)
                                  .Set("name", skip.name);
      if (!skip.kind.empty()) {
        entry.Set("kind", skip.kind);
      }
      if (!skip.profile.empty()) {
        entry.Set("profile", skip.profile);
      }
      list.Append(std::move(entry));
    }
    base::DictValue root = base::DictValue()
                               .Set("imported", imported.ToDict())
                               .Set("alreadyInClair", already.ToDict())
                               .Set("skipped", std::move(list));
    return base::WriteJson(root).value_or("{}");
  }
};

// Whether a tab's URL can be a tab in Clair: a web page, a file or one of
// Clair's own pages. Arc's and Dia's own schemes can't.
bool IsOpenableURL(const GURL& url) {
  return url.is_valid() &&
         (url.SchemeIsHTTPOrHTTPS() || url.SchemeIsFile() ||
          url.SchemeIs("chrome") || url.SchemeIs("about"));
}

// --- Reading the copies, on a blocking sequence ---

// SQLite's quick_check: a copy torn as it was made fails it.
bool PassesQuickCheck(sql::Database& db) {
  sql::Statement check(db.GetUniqueStatement("PRAGMA quick_check"));
  return check.Step() && check.ColumnString(0) == "ok";
}

struct HistoryRead {
  bool ok = false;
  history::URLRows rows;
};

base::Time FromChromiumTime(int64_t microseconds) {
  return base::Time::FromDeltaSinceWindowsEpoch(
      base::Microseconds(microseconds));
}

// A Chromium `History` copy's visible pages.
HistoryRead ReadChromiumHistory(const base::FilePath& path) {
  HistoryRead result;
  // Read-write, though only read: SQLite can roll back a hot journal or fold
  // in a log only with write access, and the copy is thrown away.
  sql::Database db(sql::DatabaseOptions(), /*tag=*/"History");
  if (!db.Open(path) || !PassesQuickCheck(db)) {
    return result;
  }
  sql::Statement pages(db.GetUniqueStatement(
      "SELECT url, title, visit_count, typed_count, last_visit_time "
      "FROM urls WHERE hidden = 0 AND last_visit_time > 0"));
  while (pages.Step()) {
    GURL url(pages.ColumnStringView(0));
    if (!url.is_valid()) {
      continue;
    }
    history::URLRow row(url);
    row.set_title(base::UTF8ToUTF16(pages.ColumnStringView(1)));
    row.set_visit_count(std::max(1, pages.ColumnInt(2)));
    row.set_typed_count(pages.ColumnInt(3));
    row.set_last_visit(FromChromiumTime(pages.ColumnInt64(4)));
    row.set_hidden(false);
    result.rows.push_back(std::move(row));
  }
  result.ok = pages.Succeeded();
  return result;
}

// Safari's exported `History.json`: `history[]` with `url`, `title`,
// `time_usec` (microseconds since 1970) and `visit_count`. A page listed
// more than once keeps its latest visit.
HistoryRead ReadSafariHistory(const base::FilePath& path) {
  HistoryRead result;
  std::string text;
  if (!base::ReadFileToString(path, &text)) {
    return result;
  }
  std::optional<base::DictValue> root =
      base::JSONReader::ReadDict(text, base::JSON_PARSE_RFC);
  const base::ListValue* entries = root ? root->FindList("history") : nullptr;
  if (!entries) {
    return result;
  }
  std::map<GURL, size_t> index_of;
  for (const base::Value& value : *entries) {
    const base::DictValue* entry = value.GetIfDict();
    if (!entry) {
      continue;
    }
    GURL url(StringOf(*entry, "url"));
    std::optional<double> time = entry->FindDouble("time_usec");
    if (!url.is_valid() || !time || *time <= 0) {
      continue;
    }
    const base::Time visit =
        base::Time::UnixEpoch() + base::Microseconds(static_cast<int64_t>(*time));
    const int count =
        static_cast<int>(entry->FindDouble("visit_count").value_or(1));
    if (auto found = index_of.find(url); found != index_of.end()) {
      history::URLRow& row = result.rows[found->second];
      if (visit > row.last_visit()) {
        row.set_last_visit(visit);
      }
      row.set_visit_count(row.visit_count() + std::max(1, count));
      continue;
    }
    history::URLRow row(url);
    row.set_title(base::UTF8ToUTF16(StringOf(*entry, "title")));
    row.set_visit_count(std::max(1, count));
    row.set_last_visit(visit);
    row.set_hidden(false);
    index_of[url] = result.rows.size();
    result.rows.push_back(std::move(row));
  }
  result.ok = true;
  return result;
}

struct FaviconsRead {
  bool ok = false;
  favicon_base::FaviconUsageDataList favicons;
  // Each wanted page's icon, at most 64 pixels wide, for its pin.
  std::map<GURL, std::vector<unsigned char>> page_icons;
};

// The icons of `pages` in a Chromium `Favicons` copy.
FaviconsRead ReadFavicons(const base::FilePath& path, std::set<GURL> pages) {
  FaviconsRead result;
  sql::Database db(sql::DatabaseOptions(), /*tag=*/"Thumbnail");
  if (!db.Open(path) || !PassesQuickCheck(db)) {
    return result;
  }
  // Chromium's favicon_base::IconType::kFavicon.
  sql::Statement icons(db.GetUniqueStatement(
      "SELECT m.page_url, f.url, b.image_data, b.width "
      "FROM icon_mapping m JOIN favicons f ON m.icon_id = f.id "
      "JOIN favicon_bitmaps b ON b.icon_id = f.id "
      "WHERE f.icon_type = 1 AND b.width > 0"));
  struct Best {
    GURL icon;
    std::vector<unsigned char> png;
    int width = 0;
  };
  // Per icon, the bitmap nearest 32 pixels; per page, the largest up to 64.
  std::map<GURL, Best> by_icon;
  std::map<GURL, std::set<GURL>> pages_of_icon;
  std::map<GURL, Best> by_page;
  while (icons.Step()) {
    GURL page(icons.ColumnStringView(0));
    if (!pages.contains(page)) {
      continue;
    }
    GURL icon(icons.ColumnStringView(1));
    const int width = icons.ColumnInt(3);
    if (!icon.is_valid()) {
      continue;
    }
    pages_of_icon[icon].insert(page);
    Best& best = by_icon[icon];
    if (best.width == 0 || std::abs(width - 32) < std::abs(best.width - 32)) {
      best = {icon, icons.ColumnBlobAsVector(2), width};
    }
    Best& page_best = by_page[page];
    if (width <= kMaxPinIconSize && width > page_best.width) {
      page_best = {icon, icons.ColumnBlobAsVector(2), width};
    }
  }
  for (auto& [icon, best] : by_icon) {
    favicon_base::FaviconUsageData data;
    data.favicon_url = icon;
    data.png_data = std::move(best.png);
    data.urls = pages_of_icon[icon];
    result.favicons.push_back(std::move(data));
  }
  for (auto& [page, best] : by_page) {
    if (!best.png.empty()) {
      result.page_icons[page] = std::move(best.png);
    }
  }
  result.ok = icons.Succeeded();
  return result;
}

// The icons of `pages` in a Clair export's `folder`, as WriteIcons in
// clair_exporter.mm writes them: `icons.json` lists each file in `icons/`, with
// its pages and, but for one only a pin kept, its address. The file comes from
// the user, so one that isn't a PNG of the size an export writes is left out.
FaviconsRead ReadIconFiles(const base::FilePath& folder,
                           std::set<GURL> pages) {
  FaviconsRead result;
  std::string text;
  if (!base::ReadFileToString(folder.Append("icons.json"), &text)) {
    return result;
  }
  std::optional<base::DictValue> root =
      base::JSONReader::ReadDict(text, base::JSON_PARSE_RFC);
  const base::ListValue* icons = root ? root->FindList("icons") : nullptr;
  if (!icons) {
    return result;
  }
  for (const base::Value& value : *icons) {
    const base::DictValue* icon = value.GetIfDict();
    const base::ListValue* listed = icon ? icon->FindList("pages") : nullptr;
    if (!listed) {
      continue;
    }
    std::set<GURL> wanted;
    for (const base::Value& page : *listed) {
      GURL url(page.is_string() ? page.GetString() : std::string());
      if (pages.contains(url)) {
        wanted.insert(std::move(url));
      }
    }
    const base::FilePath name(StringOf(*icon, "file"));
    if (wanted.empty() || name.empty() || name != name.BaseName() ||
        name.ReferencesParent()) {
      continue;
    }
    const base::FilePath file = folder.Append("icons").Append(name);
    if (base::IsLink(file)) {
      continue;
    }
    std::optional<std::vector<uint8_t>> png = base::ReadFileToBytes(file);
    if (!png) {
      continue;
    }
    const SkBitmap bitmap = gfx::PNGCodec::Decode(*png);
    if (bitmap.drawsNothing() || bitmap.width() > kMaxPinIconSize ||
        bitmap.height() > kMaxPinIconSize) {
      continue;
    }
    for (const GURL& page : wanted) {
      result.page_icons[page] = *png;
    }
    GURL url(StringOf(*icon, "url"));
    if (url.is_valid()) {
      favicon_base::FaviconUsageData data;
      data.favicon_url = std::move(url);
      data.png_data = std::move(*png);
      data.urls = std::move(wanted);
      result.favicons.push_back(std::move(data));
    }
  }
  result.ok = true;
  return result;
}

struct SessionRead {
  bool ok = false;
  std::vector<PlanItem> pinned;
  std::vector<PlanItem> today;
};

// Chrome's last session, read from the copy of its `Sessions` folder with
// Chromium's own reader, on `backend`'s sequence. Each window, in order, gives
// its pinned tabs and its other tabs; the two tabs of a split become one split
// with its ratio; groups are ignored.
SessionRead ReadChromeSession(
    scoped_refptr<sessions::CommandStorageBackend> backend) {
  SessionRead result;
  sessions::CommandStorageBackend::ReadCommandsResult read =
      backend->ReadLastSessionCommands();
  std::vector<std::unique_ptr<sessions::SessionWindow>> windows;
  SessionID active_window = SessionID::InvalidValue();
  std::string platform_session;
  std::set<SessionID> discarded;
  [[maybe_unused]] sessions::SessionReplayResult replay =
      sessions::RestoreSessionFromCommands(read.commands, &windows,
                                           &active_window, &platform_session,
                                           &discarded);
  for (const std::unique_ptr<sessions::SessionWindow>& window : windows) {
    if (window->type != sessions::SessionWindow::TYPE_NORMAL) {
      continue;
    }
    std::vector<sessions::SessionTab*> tabs;
    for (const std::unique_ptr<sessions::SessionTab>& tab : window->tabs) {
      tabs.push_back(tab.get());
    }
    std::ranges::stable_sort(tabs, {}, &sessions::SessionTab::tab_visual_index);
    std::map<split_tabs::SplitTabId, double> ratios;
    for (const std::unique_ptr<sessions::SessionSplitTab>& split :
         window->split_tabs) {
      ratios[split->id_] = split->split_visual_data_.split_ratio();
    }
    // The first tab of each split, waiting for its partner.
    std::map<split_tabs::SplitTabId, std::pair<PlanTab, bool>> waiting;
    for (sessions::SessionTab* tab : tabs) {
      if (tab->navigations.empty()) {
        continue;
      }
      const sessions::SerializedNavigationEntry& entry =
          tab->navigations[tab->normalized_navigation_index()];
      PlanTab page{entry.virtual_url(), base::UTF16ToUTF8(entry.title()), {}};
      std::vector<PlanItem>& list = tab->pinned ? result.pinned : result.today;
      if (tab->split_id) {
        auto partner = waiting.find(*tab->split_id);
        if (partner == waiting.end()) {
          waiting[*tab->split_id] = {page, tab->pinned};
          continue;
        }
        PlanItem split;
        split.kind = PlanItem::Kind::kSplit;
        split.panes = {partner->second.first, page};
        auto ratio = ratios.find(*tab->split_id);
        split.ratio = ratio != ratios.end() ? ratio->second : 0.5;
        (partner->second.second ? result.pinned : result.today)
            .push_back(std::move(split));
        waiting.erase(partner);
        continue;
      }
      PlanItem item;
      item.tab = page;
      list.push_back(std::move(item));
    }
    // A split whose partner wasn't saved is a tab.
    for (auto& [id, tab] : waiting) {
      PlanItem item;
      item.tab = tab.first;
      (tab.second ? result.pinned : result.today).push_back(std::move(item));
    }
  }
  result.ok = !sessions::IsCommandStorageReadError(read.status);
  return result;
}

// --- History, on the history thread ---

// Keeps the pages the destination hasn't visited at or after the source's
// last visit, looked up in its visits, and drops pages history would expire.
class FilterHistoryTask : public history::HistoryDBTask {
 public:
  using Done = base::OnceCallback<void(history::URLRows kept, int already)>;

  FilterHistoryTask(history::URLRows rows, Done done)
      : rows_(std::move(rows)), done_(std::move(done)) {}

  bool RunOnDBThread(history::HistoryBackend* backend,
                     history::HistoryDatabase* db) override {
    for (history::URLRow& row : rows_) {
      if (backend && backend->IsExpiredVisitTime(row.last_visit())) {
        continue;
      }
      history::URLRow existing;
      const history::URLID id = db ? db->GetRowForURL(row.url(), &existing) : 0;
      history::VisitRow visit;
      if (id && db->GetMostRecentVisitForURL(
                    id, &visit, history::VisitQuery404sPolicy::kInclude404s) &&
          visit.visit_time >= row.last_visit()) {
        ++already_;
        continue;
      }
      kept_.push_back(std::move(row));
    }
    return true;
  }

  void DoneRunOnMainThread() override {
    std::move(done_).Run(std::move(kept_), already_);
  }

 private:
  history::URLRows rows_;
  history::URLRows kept_;
  int already_ = 0;
  Done done_;
};

// --- Waiting for the bookmarks to load ---

// Waits for a profile's bookmarks to be ready for writing: its
// BookmarkMergedSurfaceService loaded, which is after the BookmarkModel has
// loaded and every one of its observers, the service's ordering trackers
// included, has heard so. Adding a bookmark before the trackers have heard
// fails their CHECK, as for a profile the import has just created.
// `loaded` runs in a task of its own, so it may delete the waiter.
class BookmarksWaiter : public BookmarkMergedSurfaceServiceObserver {
 public:
  BookmarksWaiter(BookmarkMergedSurfaceService* service,
                  base::OnceClosure loaded)
      : loaded_(std::move(loaded)) {
    observation_.Observe(service);
  }

  void BookmarkMergedSurfaceServiceLoaded() override {
    observation_.Reset();
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, std::move(loaded_));
  }
  void BookmarkMergedSurfaceServiceBeingDeleted() override {
    observation_.Reset();
  }
  void BookmarkNodeAdded(const BookmarkParentFolder&, size_t) override {}
  void BookmarkNodesRemoved(
      const BookmarkParentFolder&,
      const base::flat_set<const bookmarks::BookmarkNode*>&) override {}
  void BookmarkNodeMoved(const BookmarkParentFolder&,
                         size_t,
                         const BookmarkParentFolder&,
                         size_t) override {}
  void BookmarkNodeChanged(const bookmarks::BookmarkNode*) override {}
  void BookmarkNodeFaviconChanged(const bookmarks::BookmarkNode*) override {}
  void BookmarkParentFolderChildrenReordered(
      const BookmarkParentFolder&) override {}
  void BookmarkAllUserNodesRemoved() override {}

 private:
  base::OnceClosure loaded_;
  base::ScopedObservation<BookmarkMergedSurfaceService,
                          BookmarkMergedSurfaceServiceObserver>
      observation_{this};
};

// --- The import ---

// A split's two URLs in either order, so a split is already there only
// when one holds both, not when two tabs or two splits do.
using SplitKey = std::pair<GURL, GURL>;
SplitKey KeyOf(const GURL& a, const GURL& b) {
  return a < b ? SplitKey(a, b) : SplitKey(b, a);
}

// --- Today tabs ---

GURL URLOf(tabs::TabInterface* tab) {
  content::WebContents* contents = tab ? tab->GetContents() : nullptr;
  if (!contents) {
    return GURL();
  }
  const GURL committed = contents->GetLastCommittedURL();
  return committed.is_empty() ? contents->GetVisibleURL() : committed;
}

// A tab of `space` at `rank` in its list, in `member`'s strip, its page not
// loaded until it's selected, as session restore's background tabs. Chromium
// counts it as looked at now, or at `last_active` when given.
tabs::TabInterface* AddUnloadedTab(ClairBrowserWindow* member,
                                   const PlanTab& tab,
                                   const std::string& space,
                                   int rank,
                                   base::Time last_active = base::Time()) {
  Profile* profile = member->browser()->GetProfile();
  content::WebContents::CreateParams params(profile);
  params.initially_hidden = true;
  params.last_active_time = last_active;
  params.desired_renderer_state =
      content::WebContents::CreateParams::kNoRendererProcess;
  std::unique_ptr<content::WebContents> contents =
      content::WebContents::Create(params);
  // Its Space, place, name and icon before it joins the strip, as a restored
  // tab's.
  ClairSpaceTabs::SetRestoredTag(contents.get(), space, rank);
  if (tab.look != TabLook()) {
    ClairSpaceTabs::SetRestoredPinTag(contents.get(), std::string(), tab.look);
  }
  std::unique_ptr<content::NavigationEntry> entry =
      content::NavigationController::CreateNavigationEntry(
          tab.url, content::Referrer(), /*initiator_origin=*/std::nullopt,
          /*initiator_base_url=*/std::nullopt,
          ui::PAGE_TRANSITION_AUTO_BOOKMARK,
          /*is_renderer_initiated=*/false, std::string(), profile,
          /*blob_url_loader_factory=*/nullptr);
  // As ContentSerializedNavigationBuilder does for a page with no saved state:
  // without one, the session saves -1 for the sequence number the page doesn't
  // have yet, and Chromium kills the page that restores it.
  std::unique_ptr<content::NavigationEntryRestoreContext> context =
      content::NavigationEntryRestoreContext::Create();
  entry->SetPageState(blink::PageState::CreateFromURL(entry->GetURL()),
                      context.get());
  entry->SetTitle(base::UTF8ToUTF16(tab.title));
  std::vector<std::unique_ptr<content::NavigationEntry>> entries;
  entries.push_back(std::move(entry));
  contents->GetController().Restore(0, content::RestoreType::kRestored,
                                    &entries);
  content::WebContents* raw = contents.get();
  TabStripModel* strip = member->browser()->tab_strip_model();
  strip->InsertWebContentsAt(strip->count(), std::move(contents),
                             AddTabTypes::ADD_NONE);
  // The session hears of a tab's URL as its page commits, which an unloaded
  // tab's hasn't, and session restore drops a tab without one: write it now,
  // as Chromium does for a tab it restores unloaded (browser_tabrestore.cc).
  if (SessionService* service =
          SessionServiceFactory::GetForProfileIfExisting(profile)) {
    service->TabRestored(raw, /*pinned=*/false);
  }
  return tabs::TabInterface::MaybeGetFromContents(raw);
}

// Whether a Today item can be written, as WriteTodayIn has always checked:
// a tab or a two-pane split whose URLs Clair can open. `invalid` is set when
// it fails for its URL, which the summary skips as "invalidURL"; an item of
// another kind is neither written nor skipped.
bool IsWritableToday(const PlanItem& item, std::string* invalid) {
  if (item.kind == PlanItem::Kind::kTab) {
    if (!IsOpenableURL(item.tab.url)) {
      *invalid = item.tab.url.possibly_invalid_spec();
      return false;
    }
    return true;
  }
  if (item.kind == PlanItem::Kind::kSplit && item.panes.size() == 2) {
    if (!IsOpenableURL(item.panes[0].url) ||
        !IsOpenableURL(item.panes[1].url)) {
      *invalid = item.panes[0].url.possibly_invalid_spec();
      return false;
    }
    return true;
  }
  return false;
}

// The number of tabs a writable Today item makes.
int TabCountOf(const PlanItem& item) {
  return item.kind == PlanItem::Kind::kSplit ? 2 : 1;
}

// Writes Today items into one Space of one window's member: skips an item
// whose URL, or whose split, the Space already shows, and adds the others
// after the Space's tabs, unloaded.
class TodayWriter {
 public:
  enum class Result { kWritten, kAlready, kNotAdded };

  TodayWriter(ClairBrowserWindow* member, std::string space)
      : member_(member), space_(std::move(space)) {
    ClairSpaceTabs* lists =
        ClairSpaceTabs::ForProfile(member_->browser()->GetProfile());
    const std::vector<tabs::TabInterface*> existing = lists->TabsIn(space_);
    for (tabs::TabInterface* tab : existing) {
      urls_.insert(URLOf(tab));
      if (tabs::TabInterface* partner = ClairSplits::PartnerOf(tab)) {
        splits_.insert(KeyOf(URLOf(tab), URLOf(partner)));
      }
    }
    rank_ = static_cast<int>(existing.size());
  }

  // Writes `item`, which IsWritableToday() accepted. `added` is set to the
  // number of tabs it added.
  Result Write(const PlanItem& item, int* added) {
    *added = 0;
    if (item.kind == PlanItem::Kind::kTab) {
      if (urls_.contains(item.tab.url)) {
        return Result::kAlready;
      }
      if (!AddUnloadedTab(member_, item.tab, space_, rank_++)) {
        return Result::kNotAdded;
      }
      urls_.insert(item.tab.url);
      *added = 1;
      return Result::kWritten;
    }
    const PlanTab& lead = item.panes[0];
    const PlanTab& trail = item.panes[1];
    if (splits_.contains(KeyOf(lead.url, trail.url))) {
      return Result::kAlready;
    }
    // Neither pane was looked at last, so the split first shows with its
    // leading one focused (ClairSplits::LastFocusedPane).
    const base::Time now = base::Time::Now();
    tabs::TabInterface* leading =
        AddUnloadedTab(member_, lead, space_, rank_++, now);
    tabs::TabInterface* trailing =
        AddUnloadedTab(member_, trail, space_, rank_++, now);
    if (leading && trailing && member_->splits()) {
      member_->splits()->Make(leading, trailing, /*other_leading=*/false,
                              item.ratio, /*focus=*/nullptr);
      if (!item.name.empty()) {
        ClairSpaceTabs::ForProfile(member_->browser()->GetProfile())
            ->SetSplitName(leading, item.name);
      }
    }
    urls_.insert(lead.url);
    urls_.insert(trail.url);
    splits_.insert(KeyOf(lead.url, trail.url));
    *added = (leading ? 1 : 0) + (trailing ? 1 : 0);
    return *added > 0 ? Result::kWritten : Result::kNotAdded;
  }

 private:
  raw_ptr<ClairBrowserWindow> member_;
  std::string space_;
  std::set<GURL> urls_;
  std::set<SplitKey> splits_;
  int rank_ = 0;
};

// --- Today tabs kept for the first window ---

// Local State: the Today items an import made with no window open, each
// {"space": id, "profile": id, "kind": "tab" or "split", "panes": [{"url",
// "title", "name"}], "ratio": share}, until the first window's member for
// the Space's profile writes them. The profile is the one the Space had when
// the item was kept: an item whose profile has gone is dropped, even when
// its Space has passed to another profile.
constexpr char kKeptTodayPref[] = "clair.kept_today";

struct KeptToday {
  std::string space;
  std::string profile;
  PlanItem item;
};

base::DictValue KeptEntryOf(const KeptToday& kept) {
  base::ListValue panes;
  auto pane = [](const PlanTab& tab) {
    return base::DictValue()
        .Set("url", tab.url.spec())
        .Set("title", tab.title)
        .Set("name", tab.look.name)
        .Set("icon", tab.look.icon);
  };
  if (kept.item.kind == PlanItem::Kind::kTab) {
    panes.Append(pane(kept.item.tab));
  } else {
    panes.Append(pane(kept.item.panes[0]));
    panes.Append(pane(kept.item.panes[1]));
  }
  return base::DictValue()
      .Set("space", kept.space)
      .Set("profile", kept.profile)
      .Set("kind", kept.item.kind == PlanItem::Kind::kTab ? "tab" : "split")
      .Set("panes", std::move(panes))
      .Set("ratio", kept.item.ratio)
      .Set("splitName", kept.item.name);
}

// The entry, or nullopt for one that doesn't read.
std::optional<KeptToday> KeptItemOf(const base::Value& value) {
  const base::DictValue* dict = value.GetIfDict();
  if (!dict) {
    return std::nullopt;
  }
  const std::string* space = dict->FindString("space");
  const std::string* profile = dict->FindString("profile");
  const std::string* kind = dict->FindString("kind");
  const base::ListValue* panes = dict->FindList("panes");
  if (!space || !profile || !kind || !panes) {
    return std::nullopt;
  }
  std::vector<PlanTab> tabs;
  for (const base::Value& pane : *panes) {
    if (!pane.is_dict()) {
      return std::nullopt;
    }
    tabs.push_back(ParseTab(pane.GetDict()));
  }
  PlanItem item;
  if (*kind == "tab" && tabs.size() == 1) {
    item.kind = PlanItem::Kind::kTab;
    item.tab = tabs[0];
  } else if (*kind == "split" && tabs.size() == 2) {
    item.kind = PlanItem::Kind::kSplit;
    item.panes = std::move(tabs);
    item.ratio = dict->FindDouble("ratio").value_or(0.5);
    item.name = StringOf(*dict, "splitName");
  } else {
    return std::nullopt;
  }
  return KeptToday{*space, *profile, std::move(item)};
}

// An item's identity in its Space: a tab's URL, or a split's two URLs in
// either order.
std::string TodayKeyOf(const std::string& space, const PlanItem& item) {
  if (item.kind == PlanItem::Kind::kTab) {
    return space + "\ntab\n" + item.tab.url.spec();
  }
  const SplitKey key = KeyOf(item.panes[0].url, item.panes[1].url);
  return space + "\nsplit\n" + key.first.spec() + "\n" + key.second.spec();
}

PrefService* KeptTodayState() {
  return g_browser_process ? g_browser_process->local_state() : nullptr;
}

// Keeps an import's Today items, reading the list once and writing it once.
class KeptTodayBatch {
 public:
  KeptTodayBatch() : state_(KeptTodayState()) {
    if (!state_) {
      return;
    }
    list_ = state_->GetList(kKeptTodayPref).Clone();
    for (const base::Value& entry : list_) {
      if (std::optional<KeptToday> kept = KeptItemOf(entry)) {
        keys_.insert(TodayKeyOf(kept->space, kept->item));
      }
    }
  }

  // Keeps `item` for `space`, of `profile`. False when the list already
  // holds it.
  bool Add(const std::string& space,
           const std::string& profile,
           const PlanItem& item) {
    if (!state_ || !keys_.insert(TodayKeyOf(space, item)).second) {
      return false;
    }
    list_.Append(KeptEntryOf({space, profile, item}));
    changed_ = true;
    return true;
  }

  void Commit() {
    if (state_ && changed_) {
      state_->SetList(kKeptTodayPref, std::move(list_));
    }
  }

 private:
  raw_ptr<PrefService> state_;
  base::ListValue list_;
  std::set<std::string> keys_;
  bool changed_ = false;
};

// Profiles whose kept tabs are being written now.
std::set<std::string>& KeptInFlight() {
  static base::NoDestructor<std::set<std::string>> profiles;
  return *profiles;
}

// Profiles whose window member couldn't be made in this launch: their kept
// tabs wait for a window group to get a member for them.
std::set<std::string>& KeptWaitingForMember() {
  static base::NoDestructor<std::set<std::string>> profiles;
  return *profiles;
}

// Writes the kept tabs of `profile_id`'s Spaces into `member`, and removes
// from the list each one written, or found already in its Space.
void WriteKeptTodayIn(const std::string& profile_id,
                      ClairBrowserWindow* member) {
  KeptInFlight().erase(profile_id);
  PrefService* state = KeptTodayState();
  if (!state) {
    return;
  }
  if (!member) {
    // Kept, and tried again when a window group gets a member for it.
    KeptWaitingForMember().insert(profile_id);
    return;
  }
  KeptWaitingForMember().erase(profile_id);
  ClairSpaceStore* store = ClairSpaceStore::Get();
  std::map<std::string, TodayWriter> writers;
  base::ListValue remaining;
  for (const base::Value& entry : state->GetList(kKeptTodayPref)) {
    std::optional<KeptToday> kept = KeptItemOf(entry);
    if (!kept) {
      continue;
    }
    const std::string& space = kept->space;
    // Another profile's, or one WriteKeptTodayTabs drops: left as it is.
    if (!store->Contains(space) || store->ProfileOf(space) != profile_id ||
        !ClairProfiles::Get()->Exists(kept->profile)) {
      remaining.Append(entry.Clone());
      continue;
    }
    std::string invalid;
    if (!IsWritableToday(kept->item, &invalid)) {
      continue;
    }
    auto writer = writers.try_emplace(space, member, space).first;
    int added = 0;
    if (writer->second.Write(kept->item, &added) ==
        TodayWriter::Result::kNotAdded) {
      remaining.Append(entry.Clone());
    }
  }
  state->SetList(kKeptTodayPref, std::move(remaining));
}

class ClairImport;
ClairImport* g_import = nullptr;

// One import: its profiles one after another, each through its steps, then the
// summary. It deletes itself when done.
class ClairImport {
 public:
  ClairImport(Plan plan,
              base::RepeatingCallback<void(double, const std::string&)> progress,
              base::OnceCallback<void(const std::string&)> done)
      : plan_(std::move(plan)),
        progress_(std::move(progress)),
        done_(std::move(done)),
        blocking_(base::ThreadPool::CreateSequencedTaskRunner(
            {base::MayBlock(), base::TaskPriority::USER_VISIBLE,
             base::TaskShutdownBehavior::SKIP_ON_SHUTDOWN})) {
    // Five steps per profile, and one per extension.
    total_steps_ = static_cast<int>(plan_.profiles.size()) * 5;
    for (const PlanProfile& profile : plan_.profiles) {
      total_steps_ += static_cast<int>(profile.extensions.size());
    }
    total_steps_ = std::max(total_steps_, 1);
  }

  void Start() { NextProfile(); }

 private:
  // --- Progress ---

  void Report(const std::string& phase, double within_step = 0) {
    progress_.Run(std::clamp((steps_done_ + within_step) / total_steps_, 0.0,
                             1.0),
                  phase);
  }

  void StepDone() { ++steps_done_; }

  // Something of the current profile's didn't come over.
  void Skip(std::string reason, std::string name, std::string kind) {
    summary_.skipped.push_back({std::move(reason), std::move(name),
                                std::move(kind),
                                plan_.profiles[index_].source_name});
  }

  // --- Profiles ---

  void NextProfile() {
    if (index_ >= plan_.profiles.size()) {
      Finish();
      return;
    }
    const PlanProfile& planned = plan_.profiles[index_];
    Report("profiles");
    created_ = false;
    first_run_space_.clear();
    if (!planned.existing.empty()) {
      ClaimIfDefault(planned.existing);
      LoadProfile(planned.existing);
      return;
    }
    // The profile of that name, so a repeat import merges into it.
    const std::string name =
        planned.new_name.empty() ? "Imported" : planned.new_name;
    for (const ClairProfiles::Info& info : ClairProfiles::Get()->List()) {
      if (info.name == name) {
        ClaimIfDefault(info.id);
        LoadProfile(info.id);
        return;
      }
    }
    created_ = true;
    // In onboarding, the profile the first run made becomes this one, renamed,
    // in place of a new profile, so only what the import brings is left.
    const std::string default_id = ClairProfiles::DefaultID();
    if (ClaimIfDefault(default_id)) {
      ClairProfiles::Get()->Rename(default_id, name);
      LoadProfile(default_id);
      return;
    }
    ClairProfiles::Get()->Create(
        name,
        base::BindOnce(&ClairImport::LoadProfile, weak_factory_.GetWeakPtr()));
  }

  // The import is about to use `id`. When it's the default profile, the first
  // run's profile and Space are claimed, and returns whether they were
  // unclaimed in onboarding: the first Space the import brings into the profile
  // then takes over the first run's.
  bool ClaimIfDefault(const std::string& id) {
    if (id != ClairProfiles::DefaultID() ||
        !ClairProfiles::Get()->Exists(id) || !ClaimFirstRunProfile()) {
      return false;
    }
    // The first run's Space: the only one, in the default profile, since no
    // window has opened and no import has used the profile.
    const std::vector<Space>& spaces = ClairSpaceStore::Get()->spaces();
    if (spaces.size() == 1 && spaces.front().profile == id) {
      first_run_space_ = spaces.front().id;
    }
    return true;
  }

  void LoadProfile(const std::string& id) {
    if (id.empty() || !ClairProfiles::Get()->Exists(id)) {
      SkipProfile();
      return;
    }
    ClairProfiles::Get()->Load(
        id, base::BindOnce(&ClairImport::ProfileLoaded,
                           weak_factory_.GetWeakPtr(), id));
  }

  void SkipProfile() {
    Skip("importFailed", plan_.profiles[index_].source_name, std::string());
    steps_done_ += 5 + static_cast<int>(plan_.profiles[index_].extensions.size());
    ++index_;
    NextProfile();
  }

  void ProfileLoaded(const std::string& id, Profile* profile) {
    if (!profile) {
      SkipProfile();
      return;
    }
    profile_ = profile;
    profile_id_ = id;
    StepDone();
    PlanProfile& planned = plan_.profiles[index_];
    if (!planned.sessions.empty()) {
      // Made here, on the UI thread, as the backend asks; it reads on, and is
      // deleted on, the blocking sequence. It looks in `<path>/Sessions`.
      auto backend = base::MakeRefCounted<sessions::CommandStorageBackend>(
          blocking_, planned.sessions.DirName(),
          sessions::CommandStorageManager::SessionType::kSessionRestore,
          /*encryptor=*/nullptr);
      blocking_->PostTaskAndReplyWithResult(
          FROM_HERE, base::BindOnce(&ReadChromeSession, std::move(backend)),
          base::BindOnce(&ClairImport::OnSessionRead,
                         weak_factory_.GetWeakPtr()));
      return;
    }
    WriteSidebar();
  }

  // Chrome's tabs join its profile's Space.
  void OnSessionRead(SessionRead read) {
    PlanProfile& planned = plan_.profiles[index_];
    if (!read.ok) {
      Skip("unreadableData", planned.source_name + "'s tabs", "todayTabs");
    }
    if (!read.pinned.empty() || !read.today.empty() ||
        planned.spaces.empty()) {
      planned.spaces.push_back({.name = planned.session_space.empty()
                                            ? planned.source_name
                                            : planned.session_space,
                                .pinned = std::move(read.pinned),
                                .today = std::move(read.today)});
    }
    WriteSidebar();
  }

  // --- Spaces, pins, folders, splits and favorites ---

  void WriteSidebar() {
    Report("sidebar");
    PlanProfile& planned = plan_.profiles[index_];
    // A new profile left with no Space gets one named after it; one that
    // took over the first run's profile, the first run's Space renamed.
    if (planned.spaces.empty() && created_ &&
        (ClairSpaceStore::Get()->SpaceCountOf(profile_id_) == 0 ||
         !first_run_space_.empty())) {
      planned.spaces.push_back({.name = ProfileName()});
    }
    space_ids_.clear();
    for (const PlanSpace& space : planned.spaces) {
      const std::string id = FindOrCreateSpace(space);
      space_ids_.push_back(id);
      // For the plan's link rules: the first of the profile's Spaces of that
      // name, which a later one merged into.
      if (!id.empty()) {
        imported_spaces_.try_emplace(
            std::make_pair(planned.source_key, space.name), id);
      }
      if (id.empty()) {
        continue;
      }
      WritePinned(PinContainer::OfSpace(id), space.pinned);
    }
    WriteFavorites(planned.favorites);
    WriteToday();
  }

  std::string ProfileName() const {
    for (const ClairProfiles::Info& info : ClairProfiles::Get()->List()) {
      if (info.id == profile_id_) {
        return info.name;
      }
    }
    return plan_.profiles[index_].new_name;
  }

  // A Space named like one of the profile's receives the import.
  std::string FindOrCreateSpace(const PlanSpace& space) {
    ClairSpaceStore* store = ClairSpaceStore::Get();
    const std::string name = space.name.empty() ? "Imported" : space.name;
    // The first Space the import brings into the first run's profile is the
    // first run's Space, renamed and given its icon, so no other is left beside
    // the imported ones.
    if (const std::string id = std::exchange(first_run_space_, std::string());
        !id.empty() && store->ProfileOf(id) == profile_id_) {
      store->Rename(id, name);
      store->SetIcon(id, space.icon);
      ++summary_.imported.spaces;
      created_spaces_.emplace_back(space.position, id);
      return id;
    }
    for (const Space& existing : store->spaces()) {
      if (existing.profile == profile_id_ && existing.name == name) {
        ++summary_.already.spaces;
        return existing.id;
      }
    }
    const std::string id = store->Create(name, space.icon, profile_id_);
    if (!id.empty()) {
      ++summary_.imported.spaces;
      created_spaces_.emplace_back(space.position, id);
    }
    return id;
  }

  // Once every profile's Spaces exist: the ones the import made follow those
  // that were there, in the order they had in the source, which profile by
  // profile isn't the one they were made in. Without positions, as from another
  // browser, they stay as they were made. One without, made for a profile that
  // had no Space, goes last.
  void OrderSpaces() {
    if (std::ranges::none_of(created_spaces_, [](const auto& space) {
          return space.first.has_value();
        })) {
      return;
    }
    std::ranges::stable_sort(created_spaces_, {}, [](const auto& space) {
      return space.first.value_or(std::numeric_limits<int>::max());
    });
    ClairSpaceStore* store = ClairSpaceStore::Get();
    for (const auto& [position, id] : created_spaces_) {
      store->Move(id, static_cast<int>(store->spaces().size()) - 1);
    }
  }

  // The URLs a container already holds, its splits' included.
  static std::set<GURL> URLsIn(const PinContainer& container) {
    std::set<GURL> urls;
    for (const Pin* pin : ClairPinStore::Get()->PinsIn(container)) {
      urls.insert(pin->url);
    }
    return urls;
  }

  // The splits a container already holds.
  static std::set<SplitKey> SplitsIn(const PinContainer& container) {
    std::map<std::string, std::vector<GURL>> panes;
    for (const Pin* pin : ClairPinStore::Get()->PinsIn(container)) {
      if (!pin->split.empty()) {
        panes[pin->split].push_back(pin->url);
      }
    }
    std::set<SplitKey> splits;
    for (const auto& [id, urls] : panes) {
      if (urls.size() == 2) {
        splits.insert(KeyOf(urls[0], urls[1]));
      }
    }
    return splits;
  }

  // Writes tabs and splits at the end of `container`, skipping URLs it
  // already holds.
  void WritePins(const PinContainer& container,
                 const std::vector<PlanItem>& items,
                 int Counts::* field) {
    ClairPinStore* store = ClairPinStore::Get();
    const std::string kind =
        field == &Counts::favorites ? "favorites" : "pinnedTabs";
    std::set<GURL> urls = URLsIn(container);
    std::set<SplitKey> splits = SplitsIn(container);
    for (const PlanItem& item : items) {
      const size_t end = store->ChildrenOf(container).size();
      if (item.kind == PlanItem::Kind::kTab) {
        if (!IsOpenableURL(item.tab.url)) {
          Skip("invalidURL", item.tab.url.possibly_invalid_spec(), kind);
          continue;
        }
        if (urls.contains(item.tab.url)) {
          ++(summary_.already.*field);
          continue;
        }
        const std::string id = store->Create(container, end, item.tab.url,
                                             item.tab.title, item.tab.look);
        if (!id.empty()) {
          urls.insert(item.tab.url);
          pin_urls_.emplace_back(id, item.tab.url);
          ++(summary_.imported.*field);
        }
      } else if (item.kind == PlanItem::Kind::kSplit &&
                 item.panes.size() == 2) {
        const PlanTab& lead = item.panes[0];
        const PlanTab& trail = item.panes[1];
        if (!IsOpenableURL(lead.url) || !IsOpenableURL(trail.url)) {
          Skip("invalidURL", lead.url.possibly_invalid_spec(), kind);
          continue;
        }
        if (splits.contains(KeyOf(lead.url, trail.url))) {
          summary_.already.*field += 2;
          continue;
        }
        const std::string split = store->CreateSplit(
            container, end, item.ratio,
            {lead.url, lead.title, lead.look},
            {trail.url, trail.title, trail.look}, item.name);
        if (split.empty()) {
          continue;
        }
        urls.insert(lead.url);
        urls.insert(trail.url);
        splits.insert(KeyOf(lead.url, trail.url));
        for (const Pin* pin : store->PinsOfSplit(split)) {
          pin_urls_.emplace_back(pin->id, pin->url);
        }
        summary_.imported.*field += 2;
      }
    }
  }

  // Pins, folders and pinned splits at the end of `container`, a Space's pinned
  // section or a folder in it, folders closed; a folder named like one of the
  // container's receives its items.
  void WritePinned(const PinContainer& container,
                   const std::vector<PlanItem>& items) {
    ClairPinStore* store = ClairPinStore::Get();
    std::vector<PlanItem> loose;
    auto flush_loose = [&] {
      WritePins(container, loose, &Counts::pinned_tabs);
      loose.clear();
    };
    for (const PlanItem& item : items) {
      if (item.kind != PlanItem::Kind::kFolder) {
        loose.push_back(item);
        continue;
      }
      flush_loose();
      // As the store keeps it, so a second import finds it, and never empty,
      // which the store refuses.
      std::string name = ClairPinStore::CleanFolderName(item.name);
      if (name.empty()) {
        name = "Folder";
      }
      std::string folder;
      for (const Folder* existing : store->FoldersIn(container)) {
        if (existing->name == name) {
          folder = existing->id;
          break;
        }
      }
      if (folder.empty()) {
        folder = store->CreateFolder(
            container, store->ChildrenOf(container).size(), name);
        if (folder.empty()) {
          continue;
        }
        store->SetOpen(folder, false);
      }
      WritePinned(PinContainer::OfFolder(container.space, folder),
                  item.children);
    }
    flush_loose();
  }

  // Favorites after the profile's own, in the source's order.
  void WriteFavorites(const std::vector<PlanItem>& items) {
    std::vector<PlanItem> flat;
    for (const PlanItem& item : items) {
      if (item.kind == PlanItem::Kind::kFolder) {
        flat.insert(flat.end(), item.children.begin(), item.children.end());
      } else {
        flat.push_back(item);
      }
    }
    WritePins(PinContainer::OfProfile(profile_id_), flat, &Counts::favorites);
  }

  // --- Today tabs ---

  void WriteToday() {
    bool any = false;
    for (const PlanSpace& space : plan_.profiles[index_].spaces) {
      any = any || !space.today.empty();
    }
    ClairWindowGroup* group =
        any ? ClairWindowGroup::MostRecentlyActive(nullptr) : nullptr;
    if (!group) {
      if (any && IsOnboardingUnfinished()) {
        // Kept for the first window.
        KeepTodayForFirstWindow();
      } else if (any) {
        Skip("importFailed", "Today tabs", "todayTabs");
      }
      SidebarDone();
      return;
    }
    group->EnsureMember(profile_id_,
                        base::BindOnce(&ClairImport::WriteTodayIn,
                                       weak_factory_.GetWeakPtr()));
  }

  void WriteTodayIn(ClairBrowserWindow* member) {
    const PlanProfile& planned = plan_.profiles[index_];
    if (!member) {
      Skip("importFailed", "Today tabs", "todayTabs");
      SidebarDone();
      return;
    }
    for (size_t i = 0; i < planned.spaces.size() && i < space_ids_.size();
         ++i) {
      const std::string& space = space_ids_[i];
      if (space.empty() || planned.spaces[i].today.empty()) {
        continue;
      }
      TodayWriter writer(member, space);
      for (const PlanItem& item : planned.spaces[i].today) {
        std::string invalid;
        if (!IsWritableToday(item, &invalid)) {
          if (!invalid.empty()) {
            Skip("invalidURL", invalid, "todayTabs");
          }
          continue;
        }
        int added = 0;
        if (writer.Write(item, &added) == TodayWriter::Result::kAlready) {
          summary_.already.today_tabs += TabCountOf(item);
        }
        summary_.imported.today_tabs += added;
      }
    }
    SidebarDone();
  }

  // The Today items that pass the checks WriteTodayIn makes, kept in Local
  // State for the first window and counted as imported; one the list already
  // holds counts as already in Clair.
  void KeepTodayForFirstWindow() {
    const PlanProfile& planned = plan_.profiles[index_];
    KeptTodayBatch batch;
    for (size_t i = 0; i < planned.spaces.size() && i < space_ids_.size();
         ++i) {
      const std::string& space = space_ids_[i];
      if (space.empty()) {
        continue;
      }
      for (const PlanItem& item : planned.spaces[i].today) {
        std::string invalid;
        if (!IsWritableToday(item, &invalid)) {
          if (!invalid.empty()) {
            Skip("invalidURL", invalid, "todayTabs");
          }
          continue;
        }
        if (batch.Add(space, profile_id_, item)) {
          summary_.imported.today_tabs += TabCountOf(item);
        } else {
          summary_.already.today_tabs += TabCountOf(item);
        }
      }
    }
    batch.Commit();
  }

  void SidebarDone() {
    StepDone();
    WriteBookmarks();
  }

  // --- Bookmarks ---

  void WriteBookmarks() {
    const PlanProfile& planned = plan_.profiles[index_];
    bookmarks::BookmarkModel* model =
        BookmarkModelFactory::GetForBrowserContext(profile_.get());
    if (!planned.bookmarks || planned.bookmarks->empty()) {
      BookmarksDone();
      return;
    }
    if (!model) {
      Skip("importFailed", "Bookmarks", "bookmarks");
      BookmarksDone();
      return;
    }
    Report("bookmarks");
    BookmarkMergedSurfaceService* surface =
        BookmarkMergedSurfaceServiceFactory::GetForProfile(profile_.get());
    if (!model->loaded() || (surface && !surface->loaded())) {
      if (!surface) {
        // No service to wait for: the model's load is what there is.
        Skip("importFailed", "Bookmarks", "bookmarks");
        BookmarksDone();
        return;
      }
      bookmarks_waiter_ = std::make_unique<BookmarksWaiter>(
          surface, base::BindOnce(&ClairImport::WriteBookmarks,
                                  weak_factory_.GetWeakPtr()));
      return;
    }
    bookmarks_waiter_.reset();
    AddBookmarks(model, model->other_node(), *planned.bookmarks);
    BookmarksDone();
  }

  // Appends `items` to `parent` as they are: a folder named like one in the
  // same place merges into it, and a URL already there is skipped. Never the
  // Bookmarks Bar, so its Heads Up dialog doesn't show.
  void AddBookmarks(bookmarks::BookmarkModel* model,
                    const bookmarks::BookmarkNode* parent,
                    const std::vector<PlanBookmark>& items) {
    for (const PlanBookmark& item : items) {
      if (item.is_folder) {
        const std::u16string title = base::UTF8ToUTF16(item.title);
        const bookmarks::BookmarkNode* folder = nullptr;
        for (const auto& child : parent->children()) {
          if (child->is_folder() && child->GetTitle() == title) {
            folder = child.get();
            break;
          }
        }
        if (!folder) {
          folder = model->AddFolder(parent, parent->children().size(), title);
        }
        if (folder) {
          AddBookmarks(model, folder, item.children);
        }
        continue;
      }
      if (!item.url.is_valid()) {
        Skip("invalidURL", item.url.possibly_invalid_spec(), "bookmarks");
        continue;
      }
      const bool present = std::ranges::any_of(
          parent->children(), [&](const auto& child) {
            return child->is_url() && child->url() == item.url;
          });
      if (present) {
        ++summary_.already.bookmarks;
        continue;
      }
      if (model->AddURL(parent, parent->children().size(),
                        base::UTF8ToUTF16(item.title), item.url)) {
        ++summary_.imported.bookmarks;
        icon_pages_.insert(item.url);
      }
    }
  }

  void BookmarksDone() {
    StepDone();
    ReadHistory();
  }

  // --- History ---

  void ReadHistory() {
    const PlanProfile& planned = plan_.profiles[index_];
    if (planned.history_db.empty() && planned.safari_history.empty()) {
      HistoryDone();
      return;
    }
    Report("history");
    const bool safari = !planned.safari_history.empty();
    blocking_->PostTaskAndReplyWithResult(
        FROM_HERE,
        safari ? base::BindOnce(&ReadSafariHistory, planned.safari_history)
               : base::BindOnce(&ReadChromiumHistory, planned.history_db),
        base::BindOnce(&ClairImport::OnHistoryRead, weak_factory_.GetWeakPtr(),
                       safari));
  }

  void OnHistoryRead(bool safari, HistoryRead read) {
    if (!read.ok) {
      Skip("unreadableData", "History", "history");
      HistoryDone();
      return;
    }
    history_rows_ = std::move(read.rows);
    history_next_ = 0;
    // History and the command bar treat every source alike but the actor's, so
    // Safari's visits say so and the others take Chromium's generic import
    // source.
    visit_source_ = safari ? history::SOURCE_SAFARI_IMPORTED
                           : history::SOURCE_OS_MIGRATION_IMPORTED;
    NextHistoryBatch();
  }

  void NextHistoryBatch() {
    history::HistoryService* service = HistoryServiceFactory::GetForProfile(
        profile_.get(), ServiceAccessType::EXPLICIT_ACCESS);
    if (!service || history_next_ >= history_rows_.size()) {
      if (history_next_ < history_rows_.size()) {
        Skip("importFailed", "History", "history");
      }
      history_rows_.clear();
      HistoryDone();
      return;
    }
    const size_t end =
        std::min(history_rows_.size(), history_next_ + kHistoryBatchSize);
    history::URLRows batch(
        std::make_move_iterator(history_rows_.begin() + history_next_),
        std::make_move_iterator(history_rows_.begin() + end));
    Report("history", static_cast<double>(history_next_) /
                          static_cast<double>(history_rows_.size()));
    history_next_ = end;
    // The filter runs on the history thread after the previous batch's
    // writes, so it sees them.
    service->ScheduleDBTask(
        FROM_HERE,
        std::make_unique<FilterHistoryTask>(
            std::move(batch), base::BindOnce(&ClairImport::HistoryFiltered,
                                             weak_factory_.GetWeakPtr())),
        &tracker_);
  }

  void HistoryFiltered(history::URLRows kept, int already) {
    summary_.already.history += already;
    if (!kept.empty()) {
      summary_.imported.history += static_cast<int>(kept.size());
      base::MakeRefCounted<ProfileWriter>(profile_.get())->AddHistoryPage(
          kept, visit_source_);
    }
    NextHistoryBatch();
  }

  void HistoryDone() {
    StepDone();
    ReadFaviconsStep();
  }

  // --- Favicons ---

  void ReadFaviconsStep() {
    const PlanProfile& planned = plan_.profiles[index_];
    for (const auto& [pin, url] : pin_urls_) {
      icon_pages_.insert(url);
    }
    for (const PlanSpace& space : planned.spaces) {
      for (const PlanItem& item : space.today) {
        icon_pages_.insert(item.tab.url);
        for (const PlanTab& pane : item.panes) {
          icon_pages_.insert(pane.url);
        }
      }
    }
    const bool files = !planned.icon_files.empty();
    if ((planned.favicons_db.empty() && !files) || icon_pages_.empty()) {
      FaviconsDone();
      return;
    }
    Report("favicons");
    blocking_->PostTaskAndReplyWithResult(
        FROM_HERE,
        files ? base::BindOnce(&ReadIconFiles, planned.icon_files, icon_pages_)
              : base::BindOnce(&ReadFavicons, planned.favicons_db, icon_pages_),
        base::BindOnce(&ClairImport::OnFaviconsRead,
                       weak_factory_.GetWeakPtr()));
  }

  void OnFaviconsRead(FaviconsRead read) {
    if (!read.ok) {
      Skip("unreadableData", "Icons", "icons");
    }
    if (!read.favicons.empty()) {
      base::MakeRefCounted<ProfileWriter>(profile_.get())->AddFavicons(
          read.favicons);
    }
    // Each pin's icon is the source's for its URL.
    ClairPinStore* store = ClairPinStore::Get();
    for (const auto& [pin, url] : pin_urls_) {
      auto png = read.page_icons.find(url);
      if (png == read.page_icons.end() || !store->Find(pin)) {
        continue;
      }
      NSData* data = [NSData dataWithBytes:png->second.data()
                                    length:png->second.size()];
      if (NSImage* image = [[NSImage alloc] initWithData:data]) {
        store->SetIcon(pin, image);
      }
    }
    FaviconsDone();
  }

  void FaviconsDone() {
    StepDone();
    pin_urls_.clear();
    icon_pages_.clear();
    extension_next_ = 0;
    NextExtension();
  }

  // --- Extensions ---

  void NextExtension() {
    const PlanProfile& planned = plan_.profiles[index_];
    if (extension_next_ >= planned.extensions.size()) {
      installer_contents_.reset();
      ++index_;
      NextProfile();
      return;
    }
    const PlanExtension& extension = planned.extensions[extension_next_];
    Report("extensions");
    const std::string name = extension.name.empty() ? extension.id
                                                    : extension.name;
    if (extensions::ExtensionRegistry::Get(profile_.get())->GetInstalledExtension(
            extension.id)) {
      Skip("alreadyInstalled", name, "extensions");
      ExtensionDone();
      return;
    }
    if (!extension.manifest ||
        (extension.checks_name && extension.name.empty())) {
      // Without the installed manifest, or the name the user was shown, there's
      // nothing to approve the store's version against, and Clair doesn't ask.
      Skip("storeFailed", name, "extensions");
      ExtensionDone();
      return;
    }
    if (!installer_contents_) {
      // The installer downloads through a WebContents of the profile.
      installer_contents_ = content::WebContents::Create(
          content::WebContents::CreateParams(profile_.get()));
    }
    // No prompt while the store's version asks for no more than the one the
    // user installed in the source.
    std::unique_ptr<extensions::InstallApproval> approval =
        extensions::InstallApproval::CreateWithNoInstallPrompt(
            profile_.get(), extension.id, extension.manifest->Clone(),
            /*strict_manifest_check=*/false);
    approval->skip_post_install_ui = true;
    if (extension.checks_name) {
      approval->expected_name = extension.name;
    }
    // Not WebstoreStandaloneInstaller, whose first step needs Google's API key.
    auto installer = base::MakeRefCounted<extensions::WebstoreInstaller>(
        profile_.get(),
        base::BindOnce(&ClairImport::ExtensionInstalled,
                       weak_factory_.GetWeakPtr()),
        base::BindOnce(&ClairImport::ExtensionFailed,
                       weak_factory_.GetWeakPtr()),
        installer_contents_.get(), extension.id, std::move(approval),
        extensions::WebstoreInstaller::INSTALL_SOURCE_OTHER);
    installer->Start();
  }

  void ExtensionInstalled(const std::string& id) {
    const PlanExtension& extension =
        plan_.profiles[index_].extensions[extension_next_];
    // Counted once, however many profiles it goes into: the user ticked it
    // once.
    if (installed_extensions_.insert(id).second) {
      ++summary_.imported.extensions;
    }
    if (!extension.enabled) {
      extensions::ExtensionRegistrar::Get(profile_.get())->DisableExtension(
          id, {extensions::disable_reason::DISABLE_USER_ACTION});
    }
    ToolbarActionsModel* model = ToolbarActionsModel::Get(profile_.get());
    if (extension.pinned && model && model->HasAction(id) &&
        !model->IsActionPinned(id)) {
      model->SetActionVisibility(id, true);
    }
    ExtensionDone();
  }

  void ExtensionFailed(const std::string& id,
                       const std::string& error,
                       extensions::WebstoreInstaller::FailureReason reason) {
    const PlanExtension& extension =
        plan_.profiles[index_].extensions[extension_next_];
    LOG(WARNING) << "Clair import: " << id << " didn't install: " << error;
    Skip("storeFailed", extension.name.empty() ? extension.id : extension.name,
         "extensions");
    ExtensionDone();
  }

  void ExtensionDone() {
    StepDone();
    ++extension_next_;
    // A new task, so an installer finishes unwinding first.
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(&ClairImport::NextExtension,
                                  weak_factory_.GetWeakPtr()));
  }

  // --- Link rules ---

  // Once every profile's Spaces exist: each rule opens links in the Clair
  // Space its source Space came over to, after Clair's own rules. A rule
  // whose match and text Clair already has is counted as already in Clair.
  void WriteLinkRules() {
    if (plan_.link_rules.empty()) {
      return;
    }
    ClairLinkRuleStore* store = ClairLinkRuleStore::Get();
    std::set<std::pair<LinkRuleMatch, std::string>> seen;
    for (const LinkRule& rule : store->rules()) {
      seen.insert({rule.match, LinkRuleText(rule.text, rule.match)});
    }
    std::vector<LinkRule> added;
    for (const PlanLinkRule& planned : plan_.link_rules) {
      auto space = imported_spaces_.find(
          std::make_pair(planned.profile, planned.space));
      const std::string text = LinkRuleText(planned.text, planned.match);
      if (space == imported_spaces_.end() ||
          !ReadLinkRuleText(text, planned.match)) {
        continue;
      }
      if (!seen.insert({planned.match, text}).second) {
        ++summary_.already.link_rules;
        continue;
      }
      added.push_back({std::string(), planned.match, text, space->second});
    }
    if (added.empty()) {
      return;
    }
    const size_t before = store->rules().size();
    store->Append(std::move(added));
    summary_.imported.link_rules +=
        static_cast<int>(store->rules().size() - before);
  }

  // --- The end ---

  void Finish() {
    OrderSpaces();
    WriteLinkRules();
    progress_.Run(1, "extensions");
    RemoveFolder(plan_.folder);
    std::string summary = summary_.ToJSON();
    auto done = std::move(done_);
    g_import = nullptr;
    delete this;
    std::move(done).Run(summary);
  }

 public:
  // Removes `folder` once it's checked to be an import's private folder in the
  // temporary directory, never anything else the plan names.
  static void RemoveFolder(const base::FilePath& folder) {
    if (folder.empty()) {
      return;
    }
    base::ThreadPool::PostTask(
        FROM_HERE,
        {base::MayBlock(), base::TaskPriority::USER_VISIBLE,
         base::TaskShutdownBehavior::BLOCK_SHUTDOWN},
        base::BindOnce(
            [](base::FilePath folder) {
              base::FilePath temp;
              if (!base::GetTempDir(&temp)) {
                return;
              }
              const base::FilePath real = base::MakeAbsoluteFilePath(folder);
              const base::FilePath real_temp = base::MakeAbsoluteFilePath(temp);
              if (real.empty() || real.DirName() != real_temp ||
                  !base::StartsWith(real.BaseName().value(), kFolderPrefix)) {
                LOG(ERROR) << "Clair import: not removing " << folder;
                return;
              }
              base::DeletePathRecursively(real);
            },
            folder));
  }

 private:
  Plan plan_;
  base::RepeatingCallback<void(double, const std::string&)> progress_;
  base::OnceCallback<void(const std::string&)> done_;
  scoped_refptr<base::SequencedTaskRunner> blocking_;
  Summary summary_;
  int total_steps_ = 1;
  int steps_done_ = 0;

  // The profile being imported.
  size_t index_ = 0;
  raw_ptr<Profile> profile_ = nullptr;
  std::string profile_id_;
  // Whether the import created the current profile, or took over the first
  // run's in its place.
  bool created_ = false;
  // The first run's Space, until the first Space the import brings into the
  // current profile takes it over.
  std::string first_run_space_;
  // Each planned Space's ID, or empty when it couldn't be made.
  std::vector<std::string> space_ids_;
  // Every profile's Spaces by (source key, planned name), for link rules.
  std::map<std::pair<std::string, std::string>, std::string> imported_spaces_;
  // The Spaces made, or taken over from the first run, with their places in the
  // source.
  std::vector<std::pair<std::optional<int>, std::string>> created_spaces_;
  // The pins written, with their URLs, for their icons.
  std::vector<std::pair<std::string, GURL>> pin_urls_;
  // The pages whose icons come over.
  std::set<GURL> icon_pages_;
  std::unique_ptr<BookmarksWaiter> bookmarks_waiter_;
  history::URLRows history_rows_;
  size_t history_next_ = 0;
  history::VisitSource visit_source_ = history::SOURCE_OS_MIGRATION_IMPORTED;
  base::CancelableTaskTracker tracker_;
  size_t extension_next_ = 0;
  // The extensions installed so far, in any profile, for the summary.
  std::set<std::string> installed_extensions_;
  std::unique_ptr<content::WebContents> installer_contents_;
  base::WeakPtrFactory<ClairImport> weak_factory_{this};
};

}  // namespace

void ApplyImportPlan(
    const std::string& plan_json,
    base::RepeatingCallback<void(double, const std::string&)> progress,
    base::OnceCallback<void(const std::string&)> done) {
  std::optional<Plan> plan = ParsePlan(plan_json);
  if (!plan || g_import) {
    LOG(ERROR) << "Clair import: "
               << (plan ? "another import is running" : "the plan didn't parse");
    if (plan && !g_import) {
      ClairImport::RemoveFolder(plan->folder);
    }
    Summary summary;
    summary.skipped.push_back(
        {"importFailed", plan ? plan->source : std::string("Import")});
    std::move(done).Run(summary.ToJSON());
    return;
  }
  g_import = new ClairImport(std::move(*plan), std::move(progress),
                             std::move(done));
  g_import->Start();
}

void RegisterKeptTodayPrefs(PrefRegistrySimple* registry) {
  registry->RegisterListPref(kKeptTodayPref);
}

void WriteKeptTodayTabs() {
  PrefService* state = KeptTodayState();
  if (!state || state->GetList(kKeptTodayPref).empty() ||
      OnboardingHoldsWindows() || browser_shutdown::IsTryingToQuit()) {
    return;
  }
  ClairWindowGroup* group = ClairWindowGroup::MostRecentlyActive(nullptr);
  if (!group || !group->shown()) {
    return;
  }
  // A tab whose Space, or its profile, has gone is dropped.
  ClairSpaceStore* store = ClairSpaceStore::Get();
  base::ListValue kept;
  std::set<std::string> profiles;
  bool dropped = false;
  for (const base::Value& entry : state->GetList(kKeptTodayPref)) {
    std::optional<KeptToday> item = KeptItemOf(entry);
    // A tab whose Space has gone, or whose profile has, is dropped, even
    // when its Space has passed to another profile.
    const std::string profile =
        item && store->Contains(item->space) ? store->ProfileOf(item->space)
                                             : std::string();
    if (profile.empty() || !ClairProfiles::Get()->Exists(profile) ||
        !ClairProfiles::Get()->Exists(item->profile)) {
      dropped = true;
      continue;
    }
    kept.Append(entry.Clone());
    profiles.insert(profile);
  }
  if (dropped) {
    state->SetList(kKeptTodayPref, std::move(kept));
  }
  for (const std::string& profile : profiles) {
    if (KeptInFlight().contains(profile)) {
      continue;
    }
    if (KeptWaitingForMember().contains(profile)) {
      // Only a window group that has a member for it now writes them.
      for (ClairWindowGroup* other : ClairWindowGroup::RegularByActivation()) {
        if (ClairBrowserWindow* member = other->MemberFor(profile)) {
          WriteKeptTodayIn(profile, member);
          break;
        }
      }
      continue;
    }
    KeptInFlight().insert(profile);
    group->EnsureMember(profile, base::BindOnce(&WriteKeptTodayIn, profile));
  }
}

base::ListValue KeptTodayItems(const std::string& space) {
  base::ListValue items;
  PrefService* state = KeptTodayState();
  if (!state) {
    return items;
  }
  auto tab_dict = [](const PlanTab& tab) {
    base::DictValue dict = base::DictValue()
                               .Set("url", tab.url.spec())
                               .Set("title", tab.title);
    if (!tab.look.name.empty()) {
      dict.Set("name", tab.look.name);
    }
    if (!tab.look.icon.empty()) {
      dict.Set("icon", tab.look.icon);
    }
    return dict;
  };
  for (const base::Value& entry : state->GetList(kKeptTodayPref)) {
    std::optional<KeptToday> kept = KeptItemOf(entry);
    if (!kept || kept->space != space) {
      continue;
    }
    if (kept->item.kind == PlanItem::Kind::kTab) {
      items.Append(base::DictValue().Set("tab", tab_dict(kept->item.tab)));
      continue;
    }
    base::ListValue panes;
    for (const PlanTab& pane : kept->item.panes) {
      panes.Append(tab_dict(pane));
    }
    base::DictValue split = base::DictValue()
                                .Set("panes", std::move(panes))
                                .Set("ratio", kept->item.ratio);
    if (!kept->item.name.empty()) {
      split.Set("name", kept->item.name);
    }
    items.Append(base::DictValue().Set("split", std::move(split)));
  }
  return items;
}

void RemoveLeftoverImportFolders() {
  base::ThreadPool::PostTask(
      FROM_HERE,
      {base::MayBlock(), base::TaskPriority::BEST_EFFORT,
       base::TaskShutdownBehavior::SKIP_ON_SHUTDOWN},
      base::BindOnce([] {
        base::FilePath temp;
        if (!base::GetTempDir(&temp)) {
          return;
        }
        base::FileEnumerator folders(
            temp, /*recursive=*/false, base::FileEnumerator::DIRECTORIES,
            std::string(kFolderPrefix) + "*");
        for (base::FilePath folder = folders.Next(); !folder.empty();
             folder = folders.Next()) {
          base::DeletePathRecursively(folder);
        }
      }));
}

tabs::TabInterface* AddUnloadedTodayTab(ClairBrowserWindow* member,
                                        const GURL& url,
                                        const std::string& title,
                                        const TabLook& look,
                                        const std::string& space,
                                        bool any_page) {
  ClairSpaceTabs* lists =
      member ? ClairSpaceTabs::ForProfile(member->browser()->GetProfile())
             : nullptr;
  const bool allowed = any_page ? url.is_valid() && !url.SchemeIs("javascript")
                                : IsOpenableURL(url);
  if (!lists || !allowed) {
    return nullptr;
  }
  PlanTab tab;
  tab.url = url;
  tab.title = title;
  tab.look = look;
  return AddUnloadedTab(member, tab, space,
                        static_cast<int>(lists->TabsIn(space).size()));
}

}  // namespace clair
