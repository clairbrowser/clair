---
status: accepted
date: 2026-11-25
decision-makers: itsjoshpark
---

# Saved sidebar data is shaped for sync

## Context and Problem Statement

Spaces, favorites, pinned tabs, folders and pinned splits are Clair's own records in Chromium's Local State (`clair.spaces`, `clair.pins`), not Chromium tab groups or pinned tabs. iCloud sync of them, as Arc has, is planned after 1.0.0. A format that sync can't use would have to be converted on every installed copy once Clair is released.

What shape should the saved data have, so that sync later adds behavior without converting what is saved?

## Decision Drivers

* Two Macs that edit different items must not overwrite each other.
* A record must still have somewhere to show when another Mac deleted what held it.
* What belongs to one Mac must not travel to another.
* The engine reads the stores before any profile loads.

## Considered Options

* One record for each item, with its place and a sort key
* One `parent` field naming a Space, a folder or a profile
* An ordered list of IDs for each container
* Arc's tree, with `childrenIds` and `parentID` on every node
* Folders in `ClairUI`'s user defaults, grouping the store's pins

## Decision Outcome

Chosen option: "One record for each item, with its place and a sort key". A change to `clair.pins`, `clair.spaces` or `clair.profiles` keeps these rules:

1. **Every Space, folder, pinned tab, split and favorite is its own record with a fractional sort key.** A move rewrites only the record that moved. The one exception is a folder moving to another Space, which also rewrites the `space` of what it holds. A pin in a pinned split names its split and its pane instead of a place and a key of its own: the split's record holds both.
2. **No record lists its children,** so an item's place is stored once.
3. **A pinned tab names its Space as well as its folder.** The folder's Space wins while the folder exists, and the tab's own is where it shows when another Mac deleted the folder.
4. **A Space and a favorite name their profile by an ID of Clair's own** (`clair.profiles` maps it to a directory). "Profile 1" on one Mac isn't "Profile 1" on another, and the map is each Mac's.
5. **What belongs to one Mac stays out of the records:** whether a folder is open (`clair.closed_groups`), the Space each window shows, the Space shown last, the tabs' session tags, and the removals Restore Last Closed Tab remembers. A pinned split's ratio and the pane focused last in it are the split's own, as its name is, and stay in its record.

The stores are in Local State, not in a profile's preferences or `UserDefaults`: Local State is read before any profile loads, it follows `--user-data-dir`, and it is where Chromium keeps the profile list the records refer to.

### Consequences

* Good, because a sync layer can send and merge records one by one.
* Good, because nothing saved has to be converted when sync arrives.
* Bad, because the Space of a pinned tab in a folder is kept twice, and a rule says which wins.
* Neutral, because sort keys grow when inserts keep landing in one gap. Each adds at most one digit, and a container's keys can be rebalanced if it ever matters.
* Neutral, because the sync change still has to add everything that isn't a format: the CloudKit transport, in `ClairUI`, and its signing; a record of deletions and of changes not yet sent; applying another Mac's changes without closing tabs; loading without dropping a record it can't place yet (today a pin whose Space or profile is missing is dropped on load, and a Space whose profile is missing takes a fallback profile, whose ID the next save writes over the one it had) and without making the first Space "Home" before the first fetch; pairing profiles between Macs; and syncing the pins' icons.

## Pros and Cons of the Options

### One record for each item, with its place and a sort key

* Good, because two Macs editing different items change different records.
* Bad, because the engine turns each "index 2 in this container" from the contract into a key between two neighbours.

### One `parent` field naming a Space, a folder or a profile

* Good, because every move rewrites one record, a folder's too.
* Bad, because a tab whose folder is missing has no Space to show in, which sync makes possible.

### An ordered list of IDs for each container

* Good, because it is the simplest for one Mac.
* Bad, because a container's whole list is one value: a reorder on one Mac and an addition on another collide, and one is lost.

### Arc's tree, with `childrenIds` and `parentID` on every node

* Bad, because it stores each place twice, and the two can disagree.
* Bad, because its generality serves Live Folders and Easels, which Clair doesn't have.

### Folders in `ClairUI`'s user defaults

* Bad, because folders would be in two stores, and the engine's tab commands couldn't skip a closed folder.

Two smaller choices follow the same reasoning. Keeping a profile's directory name in the records and converting it when sync arrives was rejected, because the conversion would run on released copies; and keeping the profile's ID in the profile's own preferences was rejected, because it can't be read until the profile loads and Spaces list before that.
