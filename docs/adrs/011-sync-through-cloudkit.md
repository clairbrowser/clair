---
status: accepted
date: 2027-01-01
decision-makers: itsjoshpark
---

# Sync through CloudKit, one record for each item

## Context and Problem Statement

A user with two Macs wants one sidebar on both, as Arc had: Spaces, folders, pinned tabs, favorites and Today tabs. [ADR 008](008-saved-sidebar-data-is-shaped-for-sync.md) gave the saved data a shape for it.

What carries the sidebar between Macs, and in what form, so that nothing the user has is lost on the way?

## Decision Drivers

* No Clair account, and no server of Clair's to run or to trust.
* Two Macs that change different things must both keep their change.
* A crash, a lost file or a half-finished upload must never read as "the user deleted this".
* A released schema can't be taken back, and old and new versions of Clair sync with each other.

## Considered Options

For the service:

* CloudKit's private database, through `CKSyncEngine`
* CloudKit by hand
* Files in iCloud Drive
* `NSUbiquitousKeyValueStore`

For the form:

* One record for each item, its properties in one encrypted payload
* A field for each property
* The whole sidebar in one record

## Decision Outcome

Chosen options: "CloudKit's private database, through `CKSyncEngine`" and "One record for each item, its properties in one encrypted payload", with these rules:

1. **One zone holds one sidebar, and an index names the zone in use.** Replacing the sidebar fills a new zone and then saves the index, so other Macs see all of it or nothing, and an upload that stops halfway changes nothing.
2. **A removal is written down as the user makes it.** What is missing without one comes back from iCloud.
3. **Changes merge by property, against what iCloud last had.** An item's place is one property. Where both changed the same one, the last to reach iCloud wins. No clock is compared.
4. **What the engine has is compared with what it had, never with iCloud's.** The engine may keep an item otherwise than it was told, as a loaded page its address, and that is no change of the user's.
5. **Clair asks iCloud by itself,** at launch, on waking, on activation and on a timer. In a trial on two Macs, pushes came late or not at all for any app. It fetches with a change token of its own: `CKSyncEngine`'s fetching missed another Clair's changes once it had sent something first.
6. **The user chooses one sidebar when two meet,** and the other is backed up. They are never combined.

### Consequences

* Good, because a property added later needs no change to the schema, and an older Clair keeps what it doesn't know.
* Good, because what merges is a function of values (`SyncState`), tested with two Macs and no iCloud.
* Bad, because a change can take up to five minutes to reach a Mac where Clair is in the background.
* Bad, because a release has to be signed with a provisioning profile, which is made again with each certificate.
* Bad, because CloudKit Console can't show what is in an item.
* Neutral, because addresses and titles are in encrypted fields, but Apple holds the keys unless the user has Advanced Data Protection on. Clair doesn't claim more.

## Pros and Cons of the Options

### CloudKit by hand

* Good, because nothing about it is hidden.
* Bad, because scheduling, batching, retries and change tokens would be Clair's to write, and they are most of what goes wrong in a sync.

### Files in iCloud Drive

* Good, because it is the least code.
* Bad, because one file is one conflict: two Macs that change different tabs overwrite each other.
* Bad, because users and organizations turn iCloud Drive off apart from iCloud.

### `NSUbiquitousKeyValueStore`

* Bad, because it holds 1 MB in all and says nothing of conflicts.

### A field for each property

* Good, because CloudKit Console would show each one's name.
* Bad, because each new property needs the schema deployed before the release that has it, and no deployed field can be removed.

### The whole sidebar in one record

* Bad, because every change conflicts with every other Mac's.
