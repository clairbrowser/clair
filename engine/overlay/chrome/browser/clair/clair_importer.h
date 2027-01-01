// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_IMPORTER_H_
#define CHROME_BROWSER_CLAIR_CLAIR_IMPORTER_H_

#include <string>

#include "base/functional/callback.h"
#include "base/values.h"

class ClairBrowserWindow;
class GURL;
class PrefRegistrySimple;

namespace tabs {
class TabInterface;
}  // namespace tabs

namespace clair {

struct TabLook;

// Writes an import plan that ClairUI read from another browser. `plan` is the
// plan's JSON, version 1. It creates the plan's new profiles and Spaces, writes
// its pins, folders, splits, favorites and Today tabs through Clair's stores,
// its bookmarks, history and favicons through Chromium's services, and installs
// its extensions from the Chrome Web Store, skipping what the destination
// already has. `progress` gets the fraction done and the phase; `done` runs
// once, at the end, with the summary's JSON. One import runs at a time: a plan
// sent while one runs, or one that doesn't parse, is done at once with a
// summary saying so. When it ends, the plan's private folder is removed.
void ApplyImportPlan(
    const std::string& plan,
    base::RepeatingCallback<void(double, const std::string&)> progress,
    base::OnceCallback<void(const std::string&)> done);

// Removes the private folders imports left in the temporary directory, as after
// a crash. Called once at launch.
void RemoveLeftoverImportFolders();

// Registers the Local State list of Today tabs an import kept because no window
// was open while onboarding was unfinished.
void RegisterKeptTodayPrefs(PrefRegistrySimple* registry);

// Writes the kept Today tabs into the most recently active window, profile by
// profile, through its member for each (made hidden if need be), skipping one
// its Space already shows; each leaves the list once handled. A profile whose
// member can't be made keeps its tabs until a window group has a member for it;
// a tab whose Space or profile has gone is dropped. ClairWindowGroup calls it
// once a group's members, a restored session's included, are in place.
void WriteKeptTodayTabs();

// Adds a Today tab to `space` in `member`'s strip, at the end of its list, its
// page not loaded until it's selected. Null for an address an import wouldn't
// take, unless `any_page`, for a tab that was open on this Mac before.
tabs::TabInterface* AddUnloadedTodayTab(ClairBrowserWindow* member,
                                        const GURL& url,
                                        const std::string& title,
                                        const TabLook& look,
                                        const std::string& space,
                                        bool any_page);

// The kept Today tabs of `space`, in order, as an import plan's items, for an
// export.
base::ListValue KeptTodayItems(const std::string& space);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_IMPORTER_H_
