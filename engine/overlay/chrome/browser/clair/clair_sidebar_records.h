// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_SIDEBAR_RECORDS_H_
#define CHROME_BROWSER_CLAIR_CLAIR_SIDEBAR_RECORDS_H_

#include <set>
#include <string>
#include <string_view>
#include <vector>

#include "base/functional/callback.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/weak_ptr.h"
#include "base/no_destructor.h"
#include "base/values.h"
#include "url/gurl.h"

class PrefRegistrySimple;
class PrefService;
@class NSData;

namespace content {
class WebContents;
}  // namespace content

namespace tabs {
class TabInterface;
}  // namespace tabs

namespace clair {

// Local State: whether removals are kept, and the IDs of what was removed.
inline constexpr char kKeepsSidebarRemovalsPref[] =
    "clair.keeps_sidebar_removals";
inline constexpr char kSidebarRemovalsPref[] = "clair.sidebar_removals";

// The sidebar as one record for each item, which ClairUI backs up and syncs with
// other Macs, and the way back. ClairHost.h has the records' form
// (-sidebarRecords) and what applying them does (-applySidebarChanges:).
//
// The stores keep Spaces, folders, pins and splits that way already
// (clair_space_store.h, clair_pin_store.h). A Today tab has no record of its
// own: what makes one is read from its page, and its ID and sort key ride in
// its session tags. A tab keeps its ID as it's pinned or unpinned.
//
// What the user removes is written down as it's removed, while removals are
// kept. So an item that is missing for another reason, such as a crash, isn't
// taken for one the user removed on every Mac.
class ClairSidebarRecords {
 public:
  // browser_prefs.cc, through clair::RegisterLocalStatePrefs.
  static void RegisterPrefs(PrefRegistrySimple* registry);

  static ClairSidebarRecords* Get();

  ClairSidebarRecords(const ClairSidebarRecords&) = delete;
  ClairSidebarRecords& operator=(const ClairSidebarRecords&) = delete;

  // { "records": [record], "unread": [Space ID] }, the latter the Spaces whose
  // Today tabs haven't come back since the launch.
  base::DictValue Read();
  // Applies { "put": [record], "remove": [ID], "force": bool }, and returns
  // { "kept": [ID], "waiting": [ID] }: what wasn't removed since it's in use,
  // and what has no place yet.
  base::DictValue Apply(const base::DictValue& changes);
  // The page's icon of a pin or a Today tab, as PNG data, or nil.
  NSData* IconOf(const std::string& id) const;

  // Brings back the Today tabs of every profile a Space uses, as an export
  // does, and runs `done` with whether all came. It needs a regular window.
  void BringTabsBack(base::OnceCallback<void(bool)> done);

  // Keeping removals starts with none.
  bool keeps_removals() const;
  void SetKeepsRemovals(bool keeps);
  std::vector<std::string> Removals() const;
  void ForgetRemovals(const std::set<std::string>& ids);

  // --- From the stores and the tab lists ---
  // The user removed the item `id`, or closed it.
  void Removed(const std::string& id);
  // A store saved: what was in `before` and isn't in `after` was removed.
  void SavedItems(const std::set<std::string>& before,
                  const std::set<std::string>& after);
  // A record may have changed: tells the host's observers, once for this
  // run-loop turn.
  void Changed();

 private:
  friend class base::NoDestructor<ClairSidebarRecords>;

  explicit ClairSidebarRecords(PrefService* local_state);
  ~ClairSidebarRecords();

  void Notify();

  const raw_ptr<PrefService> prefs_;
  // Whether another Mac's changes are being applied, which aren't the user's.
  bool applying_ = false;
  bool notify_posted_ = false;
  base::WeakPtrFactory<ClairSidebarRecords> weak_factory_{this};
};

// The address a Today tab's record has: its page's, or the one it's loading.
GURL RecordURLOf(content::WebContents* contents);
// Whether an item at `url` syncs. Others, such as a file, stay on their Mac.
bool IsSyncedURL(const GURL& url);
// The Today tab whose record has `id`, in any profile, or null.
tabs::TabInterface* TabWithRecordID(const std::string& id);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_SIDEBAR_RECORDS_H_
