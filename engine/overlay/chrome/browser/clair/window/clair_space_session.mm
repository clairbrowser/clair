// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_space_session.h"

#include <algorithm>
#include <map>
#include <optional>

#include "base/strings/string_number_conversions.h"
#include "base/strings/string_util.h"
#include "base/time/time.h"
#include "base/uuid.h"
#import "chrome/browser/clair/clair_pin_store.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_window_group.h"
#include "chrome/common/webui_url_constants.h"
#include "components/sessions/core/session_types.h"
#include "components/tabs/public/tab_interface.h"
#include "content/public/browser/web_contents.h"
#include "content/public/common/url_constants.h"
#include "url/gurl.h"

namespace clair {

std::map<std::string, std::string> SpaceSessionData(
    content::WebContents* contents) {
  return ClairSpaceTabs::SessionTags(contents);
}

void AddSpaceExtraData(tabs::TabInterface* tab,
                       std::map<std::string, std::string>* extra_data) {
  if (!tab || !extra_data) {
    return;
  }
  for (const auto& [key, value] : ClairSpaceTabs::SessionTags(tab->GetContents())) {
    (*extra_data)[key] = value;
  }
}

void ReadSpaceExtraData(content::WebContents* contents,
                        const std::map<std::string, std::string>& extra_data) {
  // The window's group, a UUID.
  if (auto group = extra_data.find(kWindowSessionKey);
      contents && group != extra_data.end() &&
      base::Uuid::ParseLowercase(group->second).is_valid()) {
    ClairSpaceTabs::SetRestoredWindowTag(contents, group->second);
  }
  // The tab binds to its pin once it joins a strip, if the pin has no tab; and
  // it keeps its name and icon.
  if (contents) {
    std::string pin;
    if (auto found = extra_data.find(kPinSessionKey);
        found != extra_data.end() &&
        base::Uuid::ParseLowercase(found->second).is_valid()) {
      pin = found->second;
    }
    TabLook look;
    if (auto found = extra_data.find(kNameSessionKey);
        found != extra_data.end() && base::IsStringUTF8(found->second)) {
      base::TruncateUTF8ToByteSize(found->second, 200, &look.name);
    }
    if (auto found = extra_data.find(kIconSessionKey);
        found != extra_data.end()) {
      look.icon = ClairSpaceStore::CleanIcon(found->second);
    }
    if (!pin.empty() || look != TabLook()) {
      ClairSpaceTabs::SetRestoredPinTag(contents, pin, look);
    }
    // (split-view spec, "Naming a split")
    if (auto found = extra_data.find(kSplitNameSessionKey);
        found != extra_data.end() && base::IsStringUTF8(found->second)) {
      std::string split_name;
      base::TruncateUTF8ToByteSize(found->second, 200, &split_name);
      if (!split_name.empty()) {
        ClairSpaceTabs::SetRestoredSplitName(contents, split_name);
      }
    }
  }
  // Its ID and key in the sidebar's records.
  if (auto found = extra_data.find(kRecordSessionKey);
      contents && found != extra_data.end() &&
      base::Uuid::ParseLowercase(found->second).is_valid()) {
    auto order = extra_data.find(kRecordOrderSessionKey);
    ClairSpaceTabs::SetRecordTag(
        contents, found->second,
        order == extra_data.end() ? std::string() : order->second);
  }
  // When it was last in use, if it's a time.
  if (auto found = extra_data.find(kLastUsedSessionKey);
      contents && found != extra_data.end()) {
    int64_t microseconds = 0;
    if (base::StringToInt64(found->second, &microseconds) && microseconds > 0) {
      ClairSpaceTabs::SetRestoredLastUsed(
          contents, base::Time::FromDeltaSinceWindowsEpoch(
                        base::Microseconds(microseconds)));
    }
  }
  auto space = extra_data.find(kSpaceSessionKey);
  // Only a Space's UUID, or a blank window's own Space, for the tab's place in
  // it: anything else is left to the window's Space.
  if (!contents || space == extra_data.end() ||
      (!base::Uuid::ParseLowercase(space->second).is_valid() &&
       !ClairSpaceTabs::IsBlankSpace(space->second))) {
    return;
  }
  std::optional<int> rank;
  if (auto order = extra_data.find(kOrderSessionKey);
      order != extra_data.end()) {
    int value = 0;
    if (base::StringToInt(order->second, &value) && value >= 0) {
      rank = value;
    }
  }
  ClairSpaceTabs::SetRestoredTag(contents, space->second, rank);
}

namespace {

// Whether the tab's current page is the new tab page.
bool IsOnNewTabPage(const sessions::SessionTab& tab) {
  if (tab.navigations.empty()) {
    return false;
  }
  const int index = std::clamp(tab.current_navigation_index, 0,
                               static_cast<int>(tab.navigations.size()) - 1);
  return IsNewTabPageURL(tab.navigations[index].virtual_url());
}

// Whether the tab is a pin's or favorite's that the last window's close
// unloaded.
bool IsUnloaded(const sessions::SessionTab& tab) {
  auto unload = tab.extra_data.find(kUnloadSessionKey);
  return unload != tab.extra_data.end() && unload->second == "1";
}

// Whether the tab is a favorite's, by the pin its session holds.
bool IsFavoritesTab(const sessions::SessionTab& tab) {
  auto pin = tab.extra_data.find(kPinSessionKey);
  if (pin == tab.extra_data.end()) {
    return false;
  }
  const Pin* record = ClairPinStore::Get()->Find(pin->second);
  return record && record->container.is_favorites();
}

}  // namespace

bool IsNewTabPageURL(const GURL& url) {
  return url.SchemeIs(content::kChromeUIScheme) &&
         (url.host() == chrome::kChromeUINewTabHost ||
          url.host() == chrome::kChromeUINewTabPageHost);
}

void DropTabsNotRestored(
    std::vector<std::unique_ptr<sessions::SessionWindow>>* windows) {
  if (!windows) {
    return;
  }
  for (std::unique_ptr<sessions::SessionWindow>& window : *windows) {
    if (window->type != sessions::SessionWindow::TYPE_NORMAL) {
      continue;
    }
    std::vector<std::unique_ptr<sessions::SessionTab>> kept;
    const int selected = window->selected_tab_index;
    int new_selected = 0;
    bool selected_dropped = false;
    for (size_t i = 0; i < window->tabs.size(); ++i) {
      const bool drop =
          IsOnNewTabPage(*window->tabs[i]) || IsUnloaded(*window->tabs[i]);
      if (static_cast<int>(i) == selected) {
        if (drop) {
          selected_dropped = true;
        } else {
          new_selected = static_cast<int>(kept.size());
        }
      }
      if (!drop) {
        kept.push_back(std::move(window->tabs[i]));
      }
    }
    // A window whose selected tab was a new tab page selects its most
    // recently active kept one, a favorite's only when it holds no other:
    // with the restore setting on, the window shows that tab when it's of
    // its Space, a favorite's coming after the Space's tabs; or else
    // another tab of the Space (ClairBrowserWindow::ShowRestoredSpace).
    if (selected_dropped) {
      auto later = [&kept](size_t i, int than) {
        const bool favorite = IsFavoritesTab(*kept[i]);
        const bool than_favorite = IsFavoritesTab(*kept[than]);
        if (favorite != than_favorite) {
          return than_favorite;
        }
        return kept[i]->last_active_time > kept[than]->last_active_time;
      };
      for (size_t i = 1; i < kept.size(); ++i) {
        if (later(i, new_selected)) {
          new_selected = static_cast<int>(i);
        }
      }
    }
    window->tabs = std::move(kept);
    window->selected_tab_index = window->tabs.empty() ? -1 : new_selected;
    // Chromium restores a split only with both its tabs: a tab left alone of
    // one comes back as a Today tab, without the split's name.
    std::map<split_tabs::SplitTabId, int> panes;
    for (const std::unique_ptr<sessions::SessionTab>& tab : window->tabs) {
      if (tab->split_id) {
        ++panes[*tab->split_id];
      }
    }
    for (std::unique_ptr<sessions::SessionTab>& tab : window->tabs) {
      if (tab->split_id && panes[*tab->split_id] < 2) {
        tab->extra_data.erase(kSplitNameSessionKey);
      }
    }
  }
  std::erase_if(*windows, [](const std::unique_ptr<sessions::SessionWindow>& w) {
    return w->type == sessions::SessionWindow::TYPE_NORMAL && w->tabs.empty();
  });
}

bool RestoresBesideBrowser(const BrowserWindowInterface* browser) {
  return browser && ClairBrowserWindow::FromBrowser(browser);
}

void AddReopenExtraData(const BrowserWindowInterface* browser,
                        std::map<std::string, std::string>* extra_data) {
  ClairBrowserWindow* window =
      browser ? ClairBrowserWindow::FromBrowser(browser) : nullptr;
  ClairWindowGroup* group = window ? ClairWindowGroup::Of(window) : nullptr;
  if (extra_data && group && group->IsLastWindowCloseCommitted()) {
    (*extra_data)[kReopenWindowKey] = "1";
  }
}

}  // namespace clair
