# Design

## Context

See proposal.md for why, and `specs/icloud-sync/spec.md` and `specs/sidebar-backup/spec.md` for the behavior.

**What is there already.**

- **Records.** `clair.spaces` and `clair.pins` keep one record for each Space, folder, pinned tab, split and favorite, with a UUID and a fractional sort key, and `clair.profiles` maps an ID of Clair's own to a profile's directory ([ADR 008](../../../docs/adrs/008-saved-sidebar-data-is-shaped-for-sync.md)). That ADR also lists what sync still has to add.
- **Today tabs have no record.** Each is a Chromium tab. Its Space, rank, name and last use ride in session tags (`ClairSpaceTabs::SessionTags`), and it has no ID that outlives the launch.
- **Tabs without a page.** The importer adds unloaded tabs (`TodayWriter` in `clair_importer.mm`), and keeps those of a profile with no window in `clair.kept_today` until one opens.
- **Loading drops what it can't place.** A pin whose Space or profile is missing is dropped as the store loads, and a Space whose profile is missing takes the fallback's.
- **The export** (`-makeExportSnapshotOfProfiles:…`, `ClairExportWriter`) gathers the sidebar with bookmarks and extensions, needs a regular window open, and brings back the tabs of a profile that isn't loaded, which loads a page. Its import adds to the sidebar and never replaces it.
- **Arc's menu** has Help › Restore Data and Help › Troubleshooting › (`docs/reference/arc-menus.md`). Arc's backups themselves weren't seen: only third parties describe dated copies of its sidebar file.
- **Signing.** `package.sh` signs with Developer ID and no provisioning profile. iCloud and push are restricted entitlements: without a profile that allows them macOS won't launch the app, and CloudKit stops a process that uses it without them.

**Prior art, read on 2026-12-31.** Cra and wBlock, neither of which uses `CKSyncEngine`, and the failures their trackers describe: a title that animates uploading without end, lost pins once the merge base was gone, one Mac's automatic archiving closing what the other had restored, and an older version resetting a newer one's data. Each has an answer below.

## Goals / Non-Goals

**Goals:**

- The engine stays the one owner of the sidebar on each Mac. Sync is another source of changes to it, as an import is.
- Everything that decides, such as merging, matching and when to send, is a function of values in `ClairUI`, tested without iCloud, an engine or a second Mac.
- No way for a missing file, a crash or a half-finished upload to read as "the user deleted this".

**Non-Goals:**

- Sync with anything but Macs running Clair, or through a server of Clair's.
- Live collaboration. Seconds to a minute is enough.
- Syncing what a later change could add, such as link rules or settings. The record format leaves room.

## Decisions

### D1. CloudKit's private database, through `CKSyncEngine`

It schedules, batches, retries, keeps change tokens, and registers for and handles pushes, which is most of what goes wrong in a hand-written sync. It needs macOS 14, and Clair needs 15.6.

- **CloudKit by hand,** as wBlock and Cra's opt-in: the same service, with the scheduling and retries to write and maintain.
- **Files in iCloud Drive,** Cra's default: one file for everything means whole-file conflicts, a user or an organization can turn iCloud Drive off separately, and Orion's users report duplicated and returning tabs with it.
- **`NSUbiquitousKeyValueStore`:** 1 MB for everything and no conflict handling.

**Tried on 2026-12-31,** since no source shows `CKSyncEngine` inside a Chromium process, with a Clair signed with a development profile:

- **Syncing works.** `ClairUI` saved a record with an encrypted field, a second launch with no saved state fetched it, and a save over a record it hadn't fetched was refused as a conflict.
- **Pushes come now and then, to any app.** A record was saved on one Mac every 15 seconds while another listened in the background. A plain AppKit app heard 2 pushes in 100 seconds. Clair with remote notification methods added to Chromium's `AppController` heard one burst in 3 minutes. Clair as it is heard nothing in its first 100 seconds, and in a later 3 minutes fetched one record half a second after it was saved. Each fetch brought everything missed until then.
- **So no patch.** Nothing showed that the methods help, and no app can count on pushes. Clair also asks by itself (D10), and a push only makes it sooner.
- **Its own fetching can't be relied on.** With two Clairs on one Mac, an engine that had sent a record before its first fetch never told of the other's changes again, in 3 runs of 5. So Clair fetches the zone with a change token of its own, and takes what the engine tells it as well. The engine still sends, retries and listens for pushes.
- **No push arrived in a virtual machine,** not even for the plain app, though its records synced.

### D2. Where each part lives

```
 engine (C++)                       ClairUI (Swift)
+----------------------------+     +--------------------------------------+
| ClairSpaceStore, PinStore, |     | SyncController: on/off, status       |
| SpaceTabs, Profiles        |     |   SyncMerge: pure functions          |
|        ^  |                |     |   SyncBase: what iCloud last had     |
|        |  v                | JSON|   SyncTransport (protocol)           |
| sidebar_records: read,     |<--->|     CloudKitTransport: CKSyncEngine  |
| apply, removals, tab IDs   |     |     FolderTransport: tests           |
|                            |<--->| SidebarBackup: files, restoring      |
+----------------------------+     +--------------------------------------+
```

`ClairHost.h` gains: every record of the sidebar as JSON, each saying whether it stays on this Mac, a call that applies a batch of changes, one that puts a whole sidebar in place, the removals not yet sent and a call that forgets them, and an observer call saying records changed, coalesced as the others are. JSON, as the import plan and the export snapshot have, so a new field needs no change to the contract. CloudKit stays in `ClairUI`, where a change needs no engine build.

### D3. `SyncTransport` is a protocol

`CloudKitTransport` is the only code that imports CloudKit. Unit tests use one in memory. The runtime suite can't be signed for iCloud, so an ad hoc package (`ClairNonOfficialPackage`) uses `FolderTransport` when an environment variable names a folder, as the updater's test feed does. A release ignores it.

### D4. One record type, with an encrypted payload

`SidebarItem`: `kind` (profile, space, folder, pin, split, tab, settings), `payload` (encrypted bytes: the item's JSON) and `icon` (encrypted bytes: its page's icon, at most 64 × 64 pixels). The record's name is the item's UUID.

- CloudKit's Production schema can only be added to, and needs a deployment by hand for each new field. With a payload it's deployed once.
- A Clair keeps the payload's keys it doesn't know and writes them back, so an older one never strips a newer one's.
- **A field for each property** would let the console show types, but every new property would need a deployment before the release that uses it, and encrypted fields can't be queried anyway.

`icon` is apart from the payload so that a rename doesn't upload the picture again.

### D5. A zone for each sidebar, and one pointer to it

The zone `Index` holds one record, `current`: the name of the zone with the sidebar in use, and its format's version. A first upload or a replacement creates a new zone `Sidebar-<uuid>`, fills it, then saves `current`, and last deletes the other sidebar zones.

- "Is there a sidebar in iCloud?" is one fetch.
- A replacement takes effect in one save, so an interrupted one changes nothing for other Macs.
- Another Mac sees `current` change, backs up its sidebar, and takes the new zone whole. Sees `current` gone: iCloud's copy was deleted, and sync turns off.
- Two Macs that upload at once both save `current`; CloudKit refuses the second, which then asks which sidebar to use.
- **Deleting and refilling one zone** would look to other Macs like a deletion first.

Only the zone `current` names is applied. When iCloud reports that the user reset their encrypted data, this Mac uploads its sidebar again as a first upload.

### D6. Today tabs get an ID

A synced Today tab carries a UUID in a session tag of its own, given when it's first listed in a user's Space and kept across relaunches, moves between windows and Restore Last Closed Tab. Its record has its Space, sort key, address, title, name, icon, split and last use.

The engine keeps an ordered list of handles for each Space, not sort keys. A tab gets a key between its neighbours' when it joins or moves, in a second tag, and lists are still written by rank in the session. A key is the record's; the rank is the list's.

A profile whose tabs haven't come back since the launch has none to read. Before a first upload, a replacement or a restore they're brought back, as for an export. At any other time `SyncBase`, or the backup before, stands for them.

A tab pinned here keeps its ID as the pin's, so the other Mac sees one item change kind and keeps its page open, and so does unpinning. A Today split is a `split` record the two tabs name, as a pinned one is.

### D7. Removals are recorded, never inferred

The engine writes the ID of each thing the user closes, removes or deletes, and of each tab automatic closing closes, to `clair.sidebar_removals` in Local State, in the same write as the removal where the store is in Local State. `ClairUI` has it forgotten once its own saved state has it, and removes it from there once iCloud confirms. Something in `SyncBase` that is missing here without such a record comes back from iCloud.

- **Comparing with the last known state** is less code, and turns a lost file into a deletion on every Mac.
- While sync is off nothing is recorded. Turning it on starts from one side whole (D5), so nothing is missed.

A tab that goes because its profile unloads, its window closes, or Clair quits isn't closed in this sense: the same code that decides whether a tab comes back decides it.

### D8. Merging by property against the last known record

`SyncBase` keeps, in a file in Clair's data folder, each record as iCloud last had it and the engine's serialized state. A merge has three sides: base, here, iCloud.

- A property only one side changed takes that side's value. The place (Space or profile, folder, split and pane, sort key) is one property, or a pin could get one Mac's folder and the other's Space.
- Both changed it: an arriving change wins over what has already been sent, and a change here not yet sent wins as it's saved on top of iCloud's. That is "last to reach iCloud", with no clock.
- **Clock times** would let a Mac with a wrong clock win every conflict.
- Equal sort keys are ordered by ID, as the stores do.

If the file is lost, everything in iCloud is taken, and what only this Mac has is sent as new.

### D9. Applying a batch

`clair_sidebar_records` applies Spaces, folders, splits, pins and tabs, in that order, then removals, and tells the observers once. What names a Space, folder or profile that hasn't arrived is held in `SyncBase`, never given to the stores, so their loading rules stay. Once a fetch is complete, whatever still names a missing Space goes to the first one, the same on every Mac.

- **New tabs** join through the importer's `TodayWriter`, unloaded, and `clair.kept_today` when the profile has no window. Neither loads a page.
- **Removed tabs** close through `close-skipping-unload.patch`'s path, after they're recorded for Restore Last Closed Tab.
- **Tabs in use** use the test automatic closing has (shown, a still, sound, capture) and Chromium's `beforeunload` state, which the updater's relaunch blockers read. The engine says which it kept, and `ClairUI` asks again until they're gone. A change to one here meanwhile sends it again as new.
- **The last Space** is never removed: the Mac that would be left with none sends it again. If both Spaces are gone, the one with the lower ID stays, so every Mac picks the same.
- Applying marks what it writes, so it isn't reported back as a change made here. Comparing with `SyncBase` catches anything left.

### D10. When something is sent and asked for

- **Changes the user makes** are reported at the end of the run-loop turn and given to `CKSyncEngine`, which batches them.
- **A Today tab's address** is sent once it has stayed the same for 10 seconds, and at most once a minute for each tab. Whether the user or the page made the navigation isn't asked: a sign-in that ends in a redirect has no gesture of its own.
- **A title or page icon** is sent with the address, and otherwise once for each address. A page that keeps changing its title sends one.
- **Last use** is sent at most once an hour for each tab, and only as its own property, so it never competes with another.
- **Changes are asked for** at launch, on waking, on activation, every minute while Clair is the active app, and every 5 minutes otherwise, besides after a push. With nothing new, each is one small request. None is made while the Mac sleeps or is offline.

### D11. Automatic closing

`clair_tab_auto_close` takes the later of this Mac's last use and the record's, and skips synced tabs unless `ClairUI` said within the hour that a fetch completed. The time's own preference stays in `UserDefaults`; `SyncController` sends and applies it as the `settings` record.

### D12. Matching profiles

Matching happens once, when a Mac takes iCloud's sidebar: by name, then the two default profiles if neither has a match, then a new profile. This Mac's `clair.profiles` then maps iCloud's ID to the local directory, so later changes go by ID. Only a profile that a Space uses or that has favorites has a record, so an unused one doesn't appear on other Macs. Removing a profile removes its record, and another Mac that hears it only drops the favorites.

### D13. Backups

One JSON file for each backup, in `Sidebar Backups` in Clair's data folder: the same records as sync sends, icons included, with the format's version, the time and the reason. One format means one reader, one way to put a sidebar in place, and a backup that is exact where an import adds.

- **A daily one** is made once the session is restored and the app is idle, and again when the date has changed. It's compared with the latest without last use, which changes all the time. It reads what is in memory and writes off the main thread.
- **Restoring** gives the engine the whole set. Items are matched by ID, so what is in both keeps its page, and the rest is added and removed as a batch is (D9), without waiting for tabs in use. Removals go to Restore Last Closed Tab.
- **With sync on,** nothing is compared from just before a restore until the restored sidebar has taken iCloud's place, after a relaunch too: what the backup hasn't is missing here without the user having removed it, and would come back. The restore replaces iCloud's sidebar (D5) rather than sending a change for each item: the other Macs take it whole, after a backup of their own, and nothing they changed meanwhile mixes with it.
- **A replacement from another Mac** waits for a regular window, which bringing tabs back needs. Restoring, and turning sync on from Settings, open one first if there is none.

Rejected:

- **A Clair export,** as first planned: it needs a window each day, holds bookmarks and extensions nobody asked to have back, and its import only adds.
- **Copies of Local State and the session files:** exact, but Chromium's own settings come along, and one could only be restored by quitting.
- **Backups in iCloud:** they would help with a lost disk, but that is what Time Machine is for, and the user's storage is limited.

### D14. Signing

- **`package.sh --profile <file>`** copies it to `Contents/embedded.provisionprofile` and signs the main app, and nothing nested, with the usual entitlements and `application-identifier`, `team-identifier`, `icloud-services` (`CloudKit`), the container, its environment (`Production`) and `aps-environment`. Without it, nothing changes.
- **`CloudKitTransport` reads its own signature's entitlements first** and never creates a `CKContainer` without them.
- **The release** writes `DEVELOPER_ID_PROFILE_BASE64` to the runner's temporary folder, passes it to `check-release-credentials.sh` and `package.sh`, and removes it with the other credentials. `verify-app.sh` checks the entitlements and the profile in the finished app.
- **The profile is no secret:** it ships in every copy. It's in the `release` environment to be beside the certificate it lists.
- **Renewing the certificate now takes two secrets.** The profile lists the certificates that may sign, so the check compares their fingerprints and says what to do.

### D15. The schema

`resources/cloudkit/schema.ckdb` holds the record types, `SidebarItem` and `Index`. The author imports it and deploys it to Production in CloudKit Console before the first release with sync. Until then, saves from a Developer ID build fail.

## Risks / Trade-offs

- **[Pushes arrive late or not at all]** → They did in the trial, for any app (D1). Clair asks every minute or five minutes too, and at launch, on waking and on activation.
- **[Closing a tab on one Mac closes it on another that wanted it]** → It's Arc's behavior and the author's choice. Tabs in use stay, and Restore Last Closed Tab brings the rest back.
- **[Giving the app an application identifier changes how the keychain or macOS sees it, and an updated Clair asks for a password or loses permissions]** → "Clair Safe Storage" is in the login keychain, whose access goes by the designated requirement, which doesn't change. Checked on a copy updated from the last release before the first release with sync.
- **[The first release that embeds a profile doesn't launch]** → The credentials check, `verify-app.sh`, and a dry run opened on a clean account before publishing. Sparkle can't roll back.
- **[Many changes at once, as Clear on a hundred tabs]** → `CKSyncEngine` sends at most 250 records in a batch, and a batch applies in one turn.
- **[A backup keeps the address of a tab closed days ago, also after the user clears history]** → Seven changed days at most, in a folder only the user can read, and a reset deletes it. `docs/product.md` says so.
- **[A damaged sidebar is backed up each day until no good one is left]** → That takes seven days with changes, and the ones from before a replacement are counted apart.
- **[iCloud storage is the user's]** → A thousand items with icons are a few megabytes. A full account shows in the status line and loses nothing.
- **[Encrypted isn't end-to-end for everyone]** → Apple holds the keys unless the user has Advanced Data Protection on. Clair's text must not claim more.

## Migration Plan

1. The author finishes the Apple side: the container, a development profile with the test Macs, the schema in Production.
2. A dry-run release with the profile, installed over the last release and on a clean account.
3. Release. Sync is off for everyone until they turn it on, and nothing saved is converted.

**Rolling back:** ship a build with the card hidden and the controller not started. Each Mac keeps its sidebar, and iCloud's copy stays for a later version. Backups don't depend on sync and stay.
