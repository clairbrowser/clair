# Proposal

## Why

Someone who uses Clair on two Macs has to build and keep up the same sidebar twice. Arc, which Clair follows, kept one sidebar on every Mac. Clair's saved data has been shaped for this since ADR 008, and iCloud gives it with no Clair account and no server of Clair's own.

## What Changes

- **A switch in Settings › General,** "Sync with iCloud", off by default, with a line saying how the sync stands.
- **One sidebar on every Mac,** as in Arc: Spaces, folders, pinned tabs, splits and Today tabs. Closing a tab on one Mac closes it on the others.
- **Favorites and profile names sync too,** which Arc Sync didn't do. Favorites belong to a profile, so the other Mac has to know which one.
- **Turning it on** uploads this Mac's sidebar when iCloud has none. When it has one, Clair asks whether to use iCloud's or replace it with this Mac's. The two are never combined.
- **A copy first.** A Mac saves a file it can import before its sidebar is replaced.
- **A tab in use isn't pulled away.** One that another Mac closed stays until the user leaves it.
- **Automatic closing looks at every Mac.** Its setting syncs, use on any Mac counts, and a Mac that hasn't heard from iCloud lately closes nothing.
- **Deleting iCloud's copy** is a button of its own. Turning sync off, or resetting Clair, leaves it.
- **The New Profile dialog** loses its line "Clair doesn't sync Profiles between computers.", with nothing in its place.
- **Releases are signed for iCloud:** the release embeds the Developer ID provisioning profile from the new `DEVELOPER_ID_PROFILE_BASE64` secret, and checks it before packaging.

Not synced: history, bookmarks, logins, extensions, link rules, every setting but automatic closing, and incognito, guest and blank windows.

This moves sync ahead of 1.0.0, where `docs/product.md` had it after.

## Capabilities

### New Capabilities

- `icloud-sync`: what syncs between a user's Macs and what doesn't, turning it on and off, how changes from another Mac apply, conflicts, the copy saved before a sidebar is replaced, and what happens when iCloud can't be used.

### Modified Capabilities

- `settings-window`: the General page gains the "Sync with iCloud" card as its last.
- `tab-auto-close`: with sync on, use on any Mac counts, and nothing closes until the Mac has heard from iCloud.
- `data-reset`: a reset turns sync off on this Mac and leaves iCloud's copy.
- `profiles`: the New Profile dialog says nothing about syncing.
- `release-distribution`: a release carries the iCloud and push entitlements, and its provisioning profile is checked before packaging.

## Impact

- **`ClairUI`:** a new `Sync/` folder (CloudKit, merging, state), the Settings card and its dialogs, and the New Profile dialog.
- **The engine:** a new overlay file that reads and applies sync records, a record of removals, IDs for Today tabs, automatic closing, and additions to `native/ClairHost.h`. It needs an engine build.
- **Packaging and release:** `package.sh`, `check-release-credentials.sh`, `verify-app.sh`, `release.yml`, the entitlements, and the release and setup documents.
- **Apple services:** the App ID `com.clairbrowser.clair` with iCloud and Push Notifications, the container `iCloud.com.clairbrowser.clair`, its schema deployed to Production, a Developer ID profile, and a development profile for testing.
- **Dependencies:** Apple's CloudKit framework. No package is added.
- **Privacy:** tab addresses and titles leave the Mac for the user's own iCloud, in encrypted fields, and only once the user turns sync on.
