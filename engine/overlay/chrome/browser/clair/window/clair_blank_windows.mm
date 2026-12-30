// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_blank_windows.h"

#include <algorithm>
#include <set>
#include <utility>

#include "base/functional/callback.h"
#include "base/no_destructor.h"
#include "base/pickle.h"
#include "chrome/browser/clair/clair_profiles.h"
#include "chrome/browser/clair/window/clair_window_group.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/ui/browser_init_state.h"
#include "chrome/browser/ui/browser_window/public/browser_window_interface.h"
#include "components/sessions/core/serialized_navigation_entry.h"
#include "components/sessions/core/session_command.h"
#include "components/sessions/core/session_service_commands.h"
#include "components/sessions/core/session_types.h"

namespace clair {

namespace {

std::set<SessionID>& BlankWindows() {
  static base::NoDestructor<std::set<SessionID>> windows;
  return *windows;
}

// The profiles whose session was restored since Clair started.
std::set<std::string>& RestoredProfiles() {
  static base::NoDestructor<std::set<std::string>> profiles;
  return *profiles;
}

}  // namespace

bool IsBlankBrowser(const BrowserWindowInterface* browser) {
  const BrowserInitState* state =
      browser ? BrowserInitState::From(browser) : nullptr;
  return state && state->create_params().clair_blank;
}

void NoteBlankWindow(SessionID window_id) {
  BlankWindows().insert(window_id);
}

bool IsBlankWindow(SessionID window_id) {
  return BlankWindows().contains(window_id);
}

bool IsMarkedBlank(const std::map<std::string, std::string>& extra_data) {
  auto mark = extra_data.find(kBlankWindowKey);
  return mark != extra_data.end() && mark->second == "1";
}

void DropBlankWindowsNotRestored(
    Profile* profile,
    std::vector<std::unique_ptr<sessions::SessionWindow>>* windows) {
  const bool first =
      RestoredProfiles().insert(ClairProfiles::IDOf(profile)).second;
  if (!windows || (first && ClairWindowGroup::RestoresEveryWindow())) {
    return;
  }
  std::erase_if(*windows,
                [](const std::unique_ptr<sessions::SessionWindow>& window) {
                  return IsMarkedBlank(window->extra_data);
                });
}

void DropDeletedPages(
    const base::RepeatingCallback<
        bool(const sessions::SerializedNavigationEntry&)>& matches,
    std::vector<std::unique_ptr<sessions::SessionCommand>>* commands) {
  // Each deleted page, by its tab and its index in the tab's history.
  std::set<std::pair<SessionID::id_type, int>> deleted;
  std::vector<std::unique_ptr<sessions::SessionWindow>> windows;
  SessionID active_window = SessionID::InvalidValue();
  std::string platform_session;
  std::set<SessionID> discarded;
  sessions::RestoreSessionFromCommands(*commands, &windows, &active_window,
                                       &platform_session, &discarded);
  for (const std::unique_ptr<sessions::SessionWindow>& window : windows) {
    for (const std::unique_ptr<sessions::SessionTab>& tab : window->tabs) {
      const int count = static_cast<int>(tab->navigations.size());
      const int shown =
          std::clamp(tab->current_navigation_index, 0, std::max(0, count - 1));
      for (int i = 0; i < count; ++i) {
        if (i != shown && matches.Run(tab->navigations[i])) {
          deleted.emplace(tab->tab_id.id(), tab->navigations[i].index());
        }
      }
    }
  }
  if (deleted.empty()) {
    return;
  }
  // Chromium keeps the command's number to itself. Its contents start with the
  // tab and the index.
  const sessions::SessionCommand::id_type update_page =
      sessions::CreateUpdateTabNavigationCommand(
          SessionID::NewUnique(), sessions::SerializedNavigationEntry())
          ->id();
  std::erase_if(
      *commands, [&](const std::unique_ptr<sessions::SessionCommand>& command) {
        if (command->id() != update_page) {
          return false;
        }
        base::PickleIterator contents = command->ContentsAsPickle();
        SessionID::id_type tab_id = 0;
        int index = 0;
        return contents.ReadInt(&tab_id) && contents.ReadInt(&index) &&
               deleted.contains({tab_id, index});
      });
}

}  // namespace clair
