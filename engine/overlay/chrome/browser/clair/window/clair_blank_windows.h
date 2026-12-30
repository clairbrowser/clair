// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BLANK_WINDOWS_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BLANK_WINDOWS_H_

#include <map>
#include <memory>
#include <string>
#include <vector>

#include "base/functional/callback_forward.h"
#include "components/sessions/core/session_id.h"

class BrowserWindowInterface;
class Profile;

namespace sessions {
class SerializedNavigationEntry;
class SessionCommand;
struct SessionWindow;
}  // namespace sessions

// A blank window is a normal browser of a regular profile whose tabs are in no
// Space (blank-window spec). BrowserWindowCreateParams::clair_blank makes one,
// so it is known before the window, the session service or a tab exists, and
// never changes.
//
// To the session it isn't one of the user's windows: opening one restores
// nothing, and closing one never waits to be reopened. The last regular
// window's close stays Chromium's pending close under it, for the regular
// window that opens next. engine/patches/clair/blank-window.patch calls these.
namespace clair {

// "1" in a blank window's extra data, in the session and in its entry for
// Restore Last Closed Tab.
inline constexpr char kBlankWindowKey[] = "clair_blank";

// Whether `browser` was created as a blank window.
bool IsBlankBrowser(const BrowserWindowInterface* browser);

// ClairBrowserWindow's constructor, for a blank window: Chromium's session
// service knows a window by its ID alone, also once its browser has gone.
void NoteBlankWindow(SessionID window_id);
bool IsBlankWindow(SessionID window_id);

// Whether a window's extra data, from the session or from Restore Last Closed
// Tab, marks it as blank.
bool IsMarkedBlank(const std::map<std::string, std::string>& extra_data);

// session_restore.cc, beside DropTabsNotRestored: drops the blank windows from
// a session of `profile`, unless every window is coming back, as with the
// restore setting on or after an update, and it's the profile's first restore
// since Clair started. A later one reads the session of windows that are still
// open.
void DropBlankWindowsNotRestored(
    Profile* profile,
    std::vector<std::unique_ptr<sessions::SessionWindow>>* windows);

// session_service.cc: takes the pages a history deletion matches out of
// `commands`, the last regular window's as its close kept them. The page each
// tab is on stays, as an open tab's does.
void DropDeletedPages(
    const base::RepeatingCallback<
        bool(const sessions::SerializedNavigationEntry&)>& matches,
    std::vector<std::unique_ptr<sessions::SessionCommand>>* commands);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BLANK_WINDOWS_H_
