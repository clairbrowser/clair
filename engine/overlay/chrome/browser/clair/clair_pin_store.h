// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_PIN_STORE_H_
#define CHROME_BROWSER_CLAIR_CLAIR_PIN_STORE_H_

#include <cstdint>
#include <deque>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <vector>

#include "base/files/file_path.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/scoped_refptr.h"
#include "base/memory/weak_ptr.h"
#include "base/no_destructor.h"
#include "base/observer_list.h"
#include "base/observer_list_types.h"
#include "base/time/time.h"
#include "url/gurl.h"

#if !defined(__OBJC__)
#error "clair_pin_store.h keeps NSImage icons; include it from .mm files"
#endif

@class NSData;
@class NSImage;

class PrefRegistrySimple;
class PrefService;

namespace base {
class SequencedTaskRunner;
}  // namespace base

namespace clair {

// Local State prefs.
inline constexpr char kPinsPref[] = "clair.pins";
inline constexpr char kClosedGroupsPref[] = "clair.closed_groups";

// Where a pin is kept: a Space's pinned section, a folder in it, or a
// profile's favorites. A folder container names its Space too. Exactly one of
// `space` and `profile` is set.
struct PinContainer {
  std::string space;
  // A folder of `space`, or empty for the section's top level.
  std::string folder;
  std::string profile;

  static PinContainer OfSpace(std::string_view space);
  static PinContainer OfFolder(std::string_view space, std::string_view folder);
  static PinContainer OfProfile(std::string_view profile);
  bool is_favorites() const { return !profile.empty(); }
  bool is_folder() const { return !folder.empty(); }
  // The pinned section this is in, or the favorites themselves: what
  // observers hear about.
  PinContainer Section() const;
  bool operator==(const PinContainer&) const = default;
  auto operator<=>(const PinContainer&) const = default;
};

// What the user gave a tab, pinned tab or favorite in place of its page's title
// and icon, which goes wherever the tab goes and to its copies. The two travel
// as one, so that nothing carries the name and leaves the icon.
struct TabLook {
  // The custom name, or empty.
  std::string name;
  // The custom icon, one emoji, or empty.
  std::string icon;

  friend bool operator==(const TabLook&, const TabLook&) = default;
};

// A pinned tab or favorite: a saved item that stays whether or not a page is
// open.
struct Pin {
  Pin();
  Pin(const Pin&);
  Pin& operator=(const Pin&);
  ~Pin();

  // A lowercase UUID, which never changes.
  std::string id;
  // Where it shows: a pin in a folder is in the folder's Space.
  PinContainer container;
  // Its sort key in its container (clair_order_key.h).
  std::string order;
  // The pinned URL.
  GURL url;
  // The page's title when its tab was last at the pinned URL; may be empty.
  std::string title;
  // Its custom name and icon.
  TabLook look;
  // The pinned or favorited split holding the pin, or empty, and its pane
  // there, 0 for the leading one. A pin in a split takes no place of its own:
  // its container is the split's, and `order` is empty.
  std::string split;
  int split_index = 0;
};

// A pinned or favorited split: two pins in one place, shown side by side when
// selected.
struct PinnedSplit {
  // A lowercase UUID, which never changes.
  std::string id;
  // Where it shows, as a pin's.
  PinContainer container;
  // Its sort key in its container.
  std::string order;
  // The leading pane's share of the width.
  double ratio = 0.5;
  // The pane focused last as its pages last left the window, 0 for the leading
  // one: the pane it opens with once they're closed.
  int focused_pane = 0;
  // Its custom name, or empty (split-view spec, "Naming a split").
  std::string name;
};

// A folder in a Space's pinned section, or in another folder.
struct Folder {
  // What holds its items.
  PinContainer Contents() const;

  // A lowercase UUID, which never changes.
  std::string id;
  // Where it shows, as a pin's: never the favorites.
  PinContainer container;
  // Its sort key in its container.
  std::string order;
  // Never empty.
  std::string name;
};

// Every pin and folder, kept in Chromium's Local State, one record each:
//
//   clair.pins  { "version": 1,
//                 "items": {
//                   "<uuid>": { "kind": "group", "space": "<space uuid>",
//                               "order": "a0", "name": "Trip" },
//                   "<uuid>": { "kind": "group", "space": "<space uuid>",
//                               "group": "<outer group uuid>",
//                               "order": "a0", "name": "Flights" },
//                   "<uuid>": { "kind": "pin", "space": "<space uuid>",
//                               "group": "<group uuid>", "order": "a0",
//                               "url": "https://…", "title": "…",
//                               "name": "…", "icon": "📚" },
//                   "<uuid>": { "kind": "pin", "profile": "<profile ID>",
//                               "order": "a0", … },
//                   "<uuid>": { "kind": "split", "space": "<space uuid>",
//                               "group": "<group uuid>", "order": "a1",
//                               "ratio": 0.5, "focus": 1,
//                               "name": "…" },
//                   "<uuid>": { "kind": "pin", "split": "<split uuid>",
//                               "index": 0, "url": "https://…", … } } }
//   clair.closed_groups  ["<group uuid>", …]   // this Mac's
//
// A folder is stored as a group ("kind": "group", and a pin's "group"), the
// name tab groups will share. A folder or a pinned tab names its Space and, in
// a folder, the folder; a favorite its profile, by the ID of
// ClairProfiles::StoredIDOf. Each record carries its sort key, and a container's children are sorted by
// it, then by ID, so a move rewrites only the record that moved, except a
// folder moving to another Space, which rewrites the Space of everything in it
// too. A pin shows in its folder's Space while the folder exists, and at the
// top level of its own Space when it's missing. Folders hold pins, splits and
// folders, up to ClairMaxFolderDepth deep: the store refuses a write that would
// go deeper or put a folder inside itself, and on load a folder whose outer
// folder is missing, that is inside itself or that is too deep goes to its
// Space's top level. A split has the place a pin has, and its two pins name it
// and their pane instead of a place of their own, so moving a split rewrites
// its record only. Its "focus" is the pane focused last, left out for the
// leading one. A split that hasn't exactly a pin for each pane on load
// keeps the pins it has as pins in its place. On load, a record whose Space or
// profile is missing, or without a valid sort key, is dropped with its icon.
//
// A pin's "icon" is its custom one, an emoji, left out without one. Its page's
// is a PNG of at most 64 × 64 pixels in
// `<user data dir>/Clair Pin Icons/<pin uuid>.png`, written and read on a
// background sequence, and not a row of Chromium's favicon database, which
// clearing history empties. It also remembers the last 25 pins and folders
// removed this session, for Restore Last Closed Tab.
class ClairPinStore {
 public:
  class Observer : public base::CheckedObserver {
   public:
    // A Space's pinned section or a profile's favorites changed: pins or
    // folders were added, removed, moved, renamed or edited, a folder was
    // opened or closed, or a pin's icon changed. `section` is never a
    // folder.
    virtual void OnPinsChanged(const PinContainer& section) = 0;
  };

  // A pin or folder removed this session.
  struct Removal {
    Removal();
    Removal(const Removal&);
    Removal& operator=(const Removal&);
    ~Removal();

    struct RemovedFolder {
      Folder folder;
      bool was_closed = false;
    };
    // For a folder's removal, the folder and then every folder in it, each
    // after the one that holds it.
    std::vector<RemovedFolder> folders;
    // The pin, or the folder's pins at every depth in the sidebar's order,
    // each with its place and key.
    std::vector<Pin> pins;
    // The split removed with its pins, or the folder's splits; or, with
    // `partner`, the split one pane closed out of, whose other pin, `partner`,
    // kept its place.
    std::vector<PinnedSplit> splits;
    std::string partner;
    base::Time time;
  };

  static constexpr size_t kMaxNameLength = 200;
  static constexpr size_t kMaxTitleLength = 1024;
  static constexpr size_t kMaxRemovals = 25;
  // The largest icon kept, in pixels.
  static constexpr int kMaxIconSize = 64;

  // browser_prefs.cc, through clair::RegisterLocalStatePrefs.
  static void RegisterPrefs(PrefRegistrySimple* registry);

  // The store, created on first use from the browser process's Local State.
  static ClairPinStore* Get();

  ClairPinStore(const ClairPinStore&) = delete;
  ClairPinStore& operator=(const ClairPinStore&) = delete;

  const Pin* Find(std::string_view id) const;
  const Folder* FindFolder(std::string_view id) const;
  const PinnedSplit* FindSplit(std::string_view id) const;
  // A split's pins, leading pane first; empty for an unknown split.
  std::vector<const Pin*> PinsOfSplit(std::string_view id) const;
  // The other pin of `pin`'s split, or null.
  const Pin* PartnerOf(std::string_view pin) const;
  // The IDs of a container's children, in order: the pins, splits and folders
  // of a Space's section's top level or of a folder, or the favorites' pins
  // and splits.
  std::vector<std::string> ChildrenOf(const PinContainer& container) const;
  // A container's pins, in order, a split's two in pane order; a Space's
  // section's top-level ones only.
  std::vector<const Pin*> PinsIn(const PinContainer& container) const;
  // Every pinned tab of a Space, its folders' included, in the sidebar's
  // order.
  std::vector<const Pin*> AllPinsIn(std::string_view space) const;
  // Every pin in a folder, at any depth, in the sidebar's order.
  std::vector<const Pin*> PinsUnder(std::string_view folder) const;
  // Every folder in a folder, at any depth, each after the one that holds it.
  std::vector<const Folder*> FoldersUnder(std::string_view folder) const;
  // A container's own folders, in order.
  std::vector<const Folder*> FoldersIn(const PinContainer& container) const;
  // The outermost closed folder holding what `container` holds, or empty:
  // the one that lists it.
  std::string ClosedFolderAround(const PinContainer& container) const;
  // A pin's, split's or folder's index among its container's children; a
  // pin in a split has its split's.
  std::optional<size_t> IndexOf(std::string_view id) const;
  // The profile a pin's tab uses: a favorite's own, or its Space's.
  std::string ProfileOf(const Pin& pin) const;
  // Its page's icon, cached, or nil.
  NSImage* IconOf(std::string_view id) const;
  // Tells one page's icon from another, or empty without one. Cheap, so it can
  // be asked for every pin.
  std::string IconKeyOf(std::string_view id) const;
  // The same as the PNG data its file has, or nil.
  NSData* IconDataOf(std::string_view id) const;
  // Whether a folder is open on this Mac.
  bool IsOpen(std::string_view folder) const;
  // Whether a window has shown the pin's tab since the outermost closed folder
  // around it closed. In memory only.
  bool WasShown(std::string_view pin) const;
  // Records that a window shows the pin's tab now, or forgets that any did.
  // It means something only while the pin's page is open. Returns whether
  // WasShown() changed; observers aren't told.
  bool SetShown(std::string_view pin, bool shown);

  // Adds a pin at `index` in `container`, and returns its ID, or an empty
  // string for an invalid URL or an unknown container. Its ID is `pin_id`, that
  // of the tab it's made from, when it's one no other item has.
  std::string Create(const PinContainer& container,
                     size_t index,
                     const GURL& url,
                     std::string_view title,
                     const TabLook& look,
                     std::string_view pin_id = std::string_view());
  // Moves a pin or a split to `index` in `container`, which may be another,
  // or a folder to `index` in a Space's section or in a folder, with
  // everything in it. A pin of a split moves its split. Refuses a folder
  // container of another Space, and a folder in the favorites, inside itself
  // or too deep. Returns whether anything moved.
  bool Move(std::string_view id, const PinContainer& container, size_t index);
  // Removes the pin, or the split holding it with both its pins. With
  // `remember`, Restore Last Closed Tab can bring it back: the caller
  // removes it before closing its tab, so the tab's own entry in Chromium's
  // recently closed list is the newer.
  void Remove(std::string_view id, bool remember);

  // Every pin, in no particular order.
  std::vector<const Pin*> All() const;
  // Adds each record, or puts it in place of the one with its ID, as another
  // Mac or a backup has them, keeping their keys. A record naming a folder that
  // doesn't exist goes to its Space's top level, as on load; one naming a Space
  // or profile that doesn't is left out. The tabs bound to them are the
  // caller's (ApplyPinRecords in clair_space_tabs.h).
  void ApplyRecords(std::vector<Folder> folders,
                    std::vector<PinnedSplit> splits,
                    std::vector<Pin> pins);
  // Saves again, as after a profile's stored ID changed.
  void SaveAgain() { Save(); }

  // --- Splits ---
  struct NewPin {
    GURL url;
    std::string title;
    TabLook look;
    // The ID the tab it's made from has in the sidebar's records, or empty.
    std::string id;
  };
  // Adds a split of two new pins, leading pane first, named `name`, at
  // `index` in `container`, and returns its ID, or an empty string for an
  // invalid URL or an unknown container.
  std::string CreateSplit(const PinContainer& container,
                          size_t index,
                          double ratio,
                          const NewPin& leading,
                          const NewPin& trailing,
                          std::string_view name);
  // Makes the pinned tab `id` a pane of a new split in its place, with equal
  // panes, beside a new pin of `added`, the leading pane when `added_leading`.
  // The pinned tab's own record stays as it is, but for its place. Returns the
  // new pin's ID, or an empty string, with nothing changed, for an invalid
  // URL, an unknown pin, a favorite or a pin already in a split.
  std::string AddToNewSplit(std::string_view id,
                            const NewPin& added,
                            bool added_leading);
  // Separate Tabs: the split's pins take its place, in pane order.
  void SeparateSplit(std::string_view id);
  // One pane of the split holding `pin` closed (Arc's behaviour): the other
  // pin takes the split's place, and `pin` goes. Restore Last Closed Tab puts
  // both back as the split.
  void TakeOutOfSplit(std::string_view pin);
  void SetSplitRatio(std::string_view id, double ratio);
  // Keeps the pane focused last, 0 or 1. Observers aren't told: it shows only
  // once the split opens.
  void SetSplitFocus(std::string_view id, int pane);
  // Move Left and Move Right on an open pinned split: its pins swap panes.
  void SwapSplitPanes(std::string_view id);
  // Names a pin or a split; an empty name clears it.
  void SetName(std::string_view id, std::string_view name);
  // Gives a pin a custom icon, one emoji; an empty one removes it.
  void SetCustomIcon(std::string_view id, std::string_view icon);
  void SetTitle(std::string_view id, std::string_view title);
  // Sets the pinned URL; ignored for an invalid one.
  void SetURL(std::string_view id, const GURL& url);
  // Keeps `icon` as its page's, nil leaving it as it is.
  void SetIcon(std::string_view id, NSImage* icon);

  // --- Folders ---
  // A folder's name as the store keeps it: trimmed and cut to
  // kMaxNameLength.
  static std::string CleanFolderName(std::string_view name);
  // Adds an empty, open folder at `index` in `container`, a Space's section or
  // a folder, and returns its ID, or an empty string for an empty name, an
  // unknown container, or a folder as deep as folders go.
  std::string CreateFolder(const PinContainer& container,
                           size_t index,
                           std::string_view name);
  // An empty name is ignored.
  void RenameFolder(std::string_view id, std::string_view name);
  // `shown` are the pins in it, at any depth, that a window shows as it
  // closes: those it lists.
  void SetOpen(std::string_view id,
               bool open,
               const std::set<std::string>& shown = {});
  // Adds a copy right after the folder with a copy of everything in it and
  // the pins' icons, the copy and every folder in it closed. Returns the
  // copy's ID, or empty.
  std::string DuplicateFolder(std::string_view id);
  // Removes the folder and everything in it; with `remember`, as one removal
  // that Restore Last Closed Tab brings back whole. Returns the pins' IDs.
  std::vector<std::string> RemoveFolder(std::string_view id, bool remember);

  // A Space was deleted, or a profile removed: its pins, folders and their
  // icons go, unremembered. Returns the IDs of the pins removed.
  std::vector<std::string> RemoveContainer(const PinContainer& container);

  // The newest pin or folder removed this session whose tabs used `profile` and
  // whose Space or profile still exists, or null.
  const Removal* NewestRemoval(std::string_view profile) const;
  // Whether `id` was removed this session, alone or in its folder, and can
  // come back.
  bool WasRemoved(std::string_view id) const;
  // Puts a removal back. A pin goes back to its place and key, in its folder
  // while the folder exists, and otherwise at the end of its Space's
  // section; a folder goes back to its key with everything in it, each folder
  // open or closed as it was, or to the end of its Space's section when its
  // outer folder is gone or has no room for it. Either goes to the end when
  // its key is now taken. Returns whether it did.
  bool Restore(const Removal* removal);
  // Puts back the removal holding the pin `id`: the pin, or its whole
  // folder.
  bool RestorePin(std::string_view id);

  void AddObserver(Observer* observer);
  void RemoveObserver(Observer* observer);

 private:
  friend class base::NoDestructor<ClairPinStore>;

  explicit ClairPinStore(PrefService* local_state);

  void Load();
  void Save();
  void SaveClosed();
  // Saves, rebuilds the children index and tells the observers about
  // `container`'s section.
  void Changed(const PinContainer& container);
  void Notify(const PinContainer& container);
  // Rebuilds every container's children, sorted by key, then by ID.
  void Index();
  // Puts each loaded folder in the one `outer` names for it, where that exists,
  // makes no loop and has room.
  void PlaceFolders(std::map<std::string, std::string> outer);
  // A split's pins follow its container.
  void PlaceSplitPins(const PinnedSplit& split);
  // Turns each split that hasn't a pin for each pane into the pins it has.
  void RepairSplits();
  // Whether `container` exists: its Space or profile, and its folder, which
  // must be of that Space.
  bool IsValid(const PinContainer& container) const;
  // How deep a container's items are in folders: 0 for a Space's section, 1 for
  // a folder in it.
  int DepthOf(const PinContainer& container) const;
  // How many folders deep a folder is, counting itself: 1 without folders.
  int HeightOf(std::string_view folder) const;
  // `id` when it's an ID no item has, or a new one.
  std::string NewID(std::string_view id) const;
  void AddPinsUnder(const PinContainer& container,
                    std::vector<const Pin*>& pins) const;
  // A key for `index` among `container`'s children without `moving`,
  // between that place's neighbours. When two of them share a key, every
  // child gets a new one first.
  std::string KeyAt(const PinContainer& container,
                    size_t index,
                    std::string_view moving);
  // Whether a child of `container` has the key `order`.
  bool KeyTaken(const PinContainer& container, std::string_view order) const;
  // The sort key of a child of a container.
  const std::string& OrderOf(std::string_view id) const;
  void Remember(Removal removal);
  void Forget(const Removal& removal);
  base::FilePath IconPath(std::string_view id) const;
  void DeleteIcon(std::string_view id);
  void IconsLoaded(std::map<std::string, std::vector<uint8_t>> icons);

  const raw_ptr<PrefService> prefs_;
  std::map<std::string, Pin> pins_;
  std::map<std::string, Folder> folders_;
  std::map<std::string, PinnedSplit> splits_;
  // The children of each container, in order.
  std::map<PinContainer, std::vector<std::string>> children_;
  std::set<std::string> closed_;
  // When a window last came to show each pin, and when each folder closed, by a
  // count. Each closed folder has its own, so one that closes around another
  // leaves what that one lists alone.
  uint64_t clock_ = 0;
  std::map<std::string, uint64_t> shown_at_;
  std::map<std::string, uint64_t> closed_at_;
  std::map<std::string, NSImage* __strong> icons_;
  std::map<std::string, std::string> icon_keys_;
  // The items as last saved, to tell which a change removed.
  std::set<std::string> saved_ids_;
  std::deque<Removal> removals_;
  base::FilePath icon_dir_;
  scoped_refptr<base::SequencedTaskRunner> file_runner_;
  base::ObserverList<Observer> observers_;
  base::WeakPtrFactory<ClairPinStore> weak_factory_{this};
};

// Whether `url` is `pinned` once both lose their query and fragment.
bool SamePinnedURL(const GURL& url, const GURL& pinned);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_PIN_STORE_H_
