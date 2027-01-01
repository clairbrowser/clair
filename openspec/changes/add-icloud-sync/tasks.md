# Tasks

## 1. Find out whether CloudKit works in Clair

Needs from the author: the container `iCloud.com.clairbrowser.clair` assigned to the App ID, and a Mac App Development profile for it that includes the test Mac.

- [ ] 1.1 Sign a local Clair with the development profile and iCloud entitlements. Verify it launches, and that `codesign -d --entitlements -` lists them
- [ ] 1.2 In a throwaway branch, run `CKSyncEngine` from `ClairUI` in that Clair. Verify a record saved on one Mac is fetched on another, or after a relaunch on the same one
- [ ] 1.3 Verify whether a push arrives with no patch while Clair is in the background. Record the answer under D1 and in Open Questions in design.md, and delete the throwaway code
- [ ] 1.4 Verify whether this VM can sign in to iCloud, and write in `docs/testing.md` which Mac the iCloud checks need

## 2. Sign for iCloud

- [ ] 2.1 Add `--profile` to `package.sh` (design D14). Verify that a package without it has the same entitlements as before and launches, and that one with the development profile carries the iCloud ones on the main app only
- [ ] 2.2 Have `check-release-credentials.sh` check the profile: decodes, not expired, App ID, container, push, and the signing certificate's fingerprint. Verify with cases in `check-release-credentials.test.sh` for each failure and the message each gives
- [ ] 2.3 Have `verify-app.sh` check the embedded profile and entitlements of a release. Verify with its test
- [ ] 2.4 Add the steps to `release.yml`: write `DEVELOPER_ID_PROFILE_BASE64` to a file, pass it to the check and to `package.sh`, and remove it in "Remove the credentials". Verify with the workflow's linter; a dry run from `main` proves it after the merge
- [ ] 2.5 Document it in `docs/releasing.md` (the secret, that it isn't confidential, the certificate's new expiry of 2028-01-30, and that renewing the certificate means a new profile, step by step, named `Clair Developer ID <year>`) and in `docs/setup.md` (the App ID, the container and the profiles). Verify each command in them runs as written
- [ ] 2.6 Add `resources/cloudkit/schema.ckdb`, and to `docs/releasing.md` how to import and deploy it. Verify with `xcrun cktool validate-schema`, or by importing it into Development

## 3. The engine

- [ ] 3.1 Add to `ClairHost.h` the sidebar's records, applying a batch, putting a whole sidebar in place, the removals and the observer call (design D2). Verify `ClairHostObjCxxTests` and a build of `ClairUI` pass with `FakeHost` updated
- [ ] 3.2 Give Today tabs an ID and a sort key in session tags, kept through pinning, unpinning, moving and Restore Last Closed Tab (D6). Verify with the runtime test of task 9.1 across a relaunch
- [ ] 3.3 Record removals in `clair.sync_removed` from every way of closing, removing and deleting, and from automatic closing, and from none of the ways a tab goes without being closed (D7). Verify the same way
- [ ] 3.4 Read every record, marking what stays on its Mac (`icloud-sync`, "Tabs that stay on their Mac"). Verify the same way
- [ ] 3.5 Apply a batch: order, unloaded tabs, tabs in use, the last Space, matching profiles by ID (D9, D12). Put a whole sidebar in place, keeping the pages of what stays (D13). Verify the same way
- [ ] 3.6 If 1.3 found it's needed, patch `app_controller_mac.mm` to pass remote notifications on. Verify a push arrives in the background
- [ ] 3.7 Have automatic closing use the record's last use and wait for iCloud (D11). Verify with the runtime test of automatic closing, extended with both cases
- [ ] 3.8 Push the branch, run `engine.yml` on it, and verify the patch check and the engine pass

## 4. Backups

Comes before sync, so that there is a way back while sync is built.

- [ ] 4.1 `SidebarRecord`: the payload, with the keys it doesn't know kept, and the format's version, which backups and sync share (D4, D13). Verify with unit tests for a round trip with unknown keys and a version too new
- [ ] 4.2 `SidebarBackup`: write, list, read and delete backups, seven daily and five from before a replacement. Verify with unit tests for the counts, a damaged file, a full disk, and the files' permissions
- [ ] 4.3 The daily backup: when it's made, comparing with the latest, and the Today tabs of a profile that isn't back. Verify with unit tests over `FakeHost` for each scenario of "A backup each day" and "A daily backup doesn't disturb"
- [ ] 4.4 Restoring: the backup before it, profiles that are gone, and putting the sidebar in place. Verify with unit tests for each scenario of "What restoring does" and "Restoring leaves profiles' data alone" that the engine doesn't decide
- [ ] 4.5 Help › Troubleshooting › Restore Sidebar… and its dialog. Verify with unit tests of the menu's items and the dialog's buttons and texts, and by looking at it in light and dark, with no backup too
- [ ] 4.6 A runtime test: delete a Space with pinned and Today tabs, restore the backup from before, and find it back in its place with an open page not reloaded. Verify it passes locally

## 5. Merging and state in ClairUI

- [ ] 5.1 `SyncMerge`: by property, the place as one, removals, equal keys, missing Spaces, the last Space (D8, D9). Verify with a unit test for each scenario of "Changes to different items all survive", "A Space removed on another Mac" and "Only what the user removed is removed"
- [ ] 5.2 Matching profiles (D12). Verify with a unit test for each scenario of "Profiles are matched between Macs"
- [ ] 5.3 `SyncBase` on disk, off the main thread. Verify with unit tests for a missing and a damaged file
- [ ] 5.4 When to send (D10). Verify with unit tests for a title that keeps changing, a page that navigates by itself, and last use within the hour

## 6. The transport

- [ ] 6.1 `SyncTransport` with an in-memory version that two controllers share. Verify with unit tests in which two sidebars meet, offline changes included
- [ ] 6.2 `CloudKitTransport`: the entitlement check, zones and the pointer, `CKSyncEngine`'s events, account changes, a full account, and an encrypted data reset (D1, D5). Verify with unit tests of how each event and error maps to a state, and by hand in 9.3
- [ ] 6.3 `FolderTransport` for ad hoc packages, documented in `docs/testing.md`. Verify with a unit test that a package not marked non-official ignores the variable

## 7. Turning it on and off

- [ ] 7.1 `SyncController`: turning on, both choices, off, deleting iCloud's copy, other accounts, launch, waking and activation. Verify with unit tests over the in-memory transport for each scenario of those requirements
- [ ] 7.2 Back up before replacing, stop if that fails, and have a restore with sync on replace iCloud's sidebar (D13). Verify with unit tests for the failure, and for a restore seen by a second Mac over the in-memory transport
- [ ] 7.3 The automatic closing time as a record. Verify with a unit test
- [ ] 7.4 Turn sync off at the start of a data reset, and add the sentence to its dialog. Verify with a unit test of the dialog's text with sync on and off

## 8. Settings and wording

- [ ] 8.1 The "Sync with iCloud" card, with every status, the line about the backup with "Restore…", and "Delete from iCloud…". Verify with a unit test of the status texts, and by looking at each state in light and dark
- [ ] 8.2 The dialogs "Which sidebar do you want to use?" and the one that confirms deleting. Verify their keys with unit tests: Esc cancels, and only a click deletes
- [ ] 8.3 Remove the note from the New Profile dialog, with its string. Verify by opening the dialog
- [ ] 8.4 Leave the sync switch out of the export by name. Verify the export's test of preferences keys passes
- [ ] 8.5 Sync the string catalog. Verify `scripts/check-localization.sh` passes

## 9. The whole of it

- [ ] 9.1 A runtime test with `FolderTransport`: a sidebar arrives from the folder, a tab closed in it closes here, one closed here is removed there, and both survive a relaunch. Verify it passes locally
- [ ] 9.2 Measure applying 500 records in a batch and the time added to a launch with sync on. Verify no visible stall, and note the figures in the pull request
- [ ] 9.3 By hand, two Macs or two accounts' worth of data on signed builds: each requirement of `icloud-sync` that needs iCloud, including offline, signed out, another account and deleting. Verify with a checklist in the pull request saying what ran where
- [ ] 9.4 Write ADR 011, "Sync through CloudKit" (D1, D4, D5, D7 and what they rejected), and add it to the index. Update `docs/product.md`: "No sync yet", syncing favorites and profiles where Arc didn't, the New Profile dialog, and backups beside the export's line, with what they keep after history is cleared. Add sync and backups to `docs/native-window.md`, with its traps. Verify the links resolve
- [ ] 9.5 Add two Changie fragments, for sync and for backups. Verify `changie batch auto --dry-run` shows them

## Workflow follow-up

- The author deploys the CloudKit schema to Production before the release.
- After the merge: a dry-run release, installed over the last release (no keychain question, permissions kept) and on a clean account, before the real one.
- Sync the delta specs into `openspec/specs/`, and add restoring the sidebar to the Purpose of `help-menu`, then delete this change's folder.
