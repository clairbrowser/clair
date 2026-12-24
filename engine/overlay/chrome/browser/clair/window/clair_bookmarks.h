// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BOOKMARKS_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BOOKMARKS_H_

#import <AppKit/AppKit.h>

#import "chrome/browser/clair/ClairHost.h"

class Browser;
class ClairBrowserWindow;

// The bookmarks the native window offers: one list, Chromium's Other Bookmarks,
// in the profile's BookmarkModel, which an incognito or guest window shares
// with its original profile.
namespace clair {

// Whether the active tab's page is bookmarked by the user, which titles
// Bookmarks > Bookmark This Page… "Edit Bookmark…".
bool IsActivePageBookmarked(Browser* browser);

// IDC_BOOKMARK_THIS_TAB in a native window. Adds the active tab's page to
// the end of Other Bookmarks under its title, unless the user has bookmarked
// it already, then shows the bookmark dialog for the new bookmark or for the
// page's most recently added one.
void BookmarkActivePage(ClairBrowserWindow* window);

// -[ClairBrowser bookmarkFolders], -updateBookmark:title:folder:,
// -removeBookmark: and -addBookmarkFolder:.
NSArray<id<ClairBookmarkFolder>>* BookmarkFolders(Browser* browser);
void UpdateBookmark(Browser* browser,
                    ClairBookmarkID bookmark_id,
                    NSString* title,
                    ClairBookmarkFolderID folder_id);
void RemoveBookmark(Browser* browser, ClairBookmarkID bookmark_id);
ClairBookmarkFolderID AddBookmarkFolder(Browser* browser, NSString* title);

// IDC_SHOW_BOOKMARK_MANAGER in a native window. Opens chrome://bookmarks on
// Other Bookmarks, the folder the Bookmarks menu lists, rather than on the
// empty Bookmarks Bar, switching to an open manager tab as Chromium does.
// The page still lists the bar: hiding it means patching Chromium's WebUI,
// which upstream reworks often.
void ShowBookmarkManager(Browser* browser);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_BOOKMARKS_H_
