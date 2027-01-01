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

- [ ] 3.1 Add to `ClairHost.h` the sync records, applying a batch, the removals and the observer call (design D2). Verify `ClairHostObjCxxTests` and a build of `ClairUI` pass with `FakeHost` updated
- [ ] 3.2 Give Today tabs an ID and a sort key in session tags, kept through pinning, unpinning, moving and Restore Last Closed Tab (D6). Verify with the runtime test of task 8.1 across a relaunch
- [ ] 3.3 Record removals in `clair.sync_removed` from every way of closing, removing and deleting, and from automatic closing, and from none of the ways a tab goes without being closed (D7). Verify the same way
- [ ] 3.4 Read every record, leaving out what stays on its Mac (`icloud-sync`, "Tabs that stay on their Mac"). Verify the same way
- [ ] 3.5 Apply a batch: order, unloaded tabs, tabs in use, the last Space, matching profiles by ID (D9, D12). Verify the same way
- [ ] 3.6 If 1.3 found it's needed, patch `app_controller_mac.mm` to pass remote notifications on. Verify a push arrives in the background
- [ ] 3.7 Have automatic closing use the record's last use and wait for iCloud (D11). Verify with the runtime test of automatic closing, extended with both cases
- [ ] 3.8 Push the branch, run `engine.yml` on it, and verify the patch check and the engine pass

## 4. Merging and state in ClairUI

- [ ] 4.1 `SyncRecord`: the payload, with the keys it doesn't know kept, and the format's version. Verify with unit tests for a round trip with unknown keys and a version too new
- [ ] 4.2 `SyncMerge`: by property, the place as one, removals, equal keys, missing Spaces, the last Space (D8, D9). Verify with a unit test for each scenario of "Changes to different items all survive", "A Space removed on another Mac" and "Only what the user removed is removed"
- [ ] 4.3 Matching profiles (D12). Verify with a unit test for each scenario of "Profiles are matched between Macs"
- [ ] 4.4 `SyncBase` on disk, off the main thread. Verify with unit tests for a missing and a damaged file
- [ ] 4.5 When to send (D10). Verify with unit tests for a title that keeps changing, a page that navigates by itself, and last use within the hour

## 5. The transport

- [ ] 5.1 `SyncTransport` with an in-memory version that two controllers share. Verify with unit tests in which two sidebars meet, offline changes included
- [ ] 5.2 `CloudKitTransport`: the entitlement check, zones and the pointer, `CKSyncEngine`'s events, account changes, a full account, and an encrypted data reset (D1, D5). Verify with unit tests of how each event and error maps to a state, and by hand in 8.3
- [ ] 5.3 `FolderTransport` for ad hoc packages, documented in `docs/testing.md`. Verify with a unit test that a package not marked non-official ignores the variable

## 6. Turning it on and off

- [ ] 6.1 `SyncController`: turning on, both choices, off, deleting iCloud's copy, other accounts, launch, waking and activation. Verify with unit tests over the in-memory transport for each scenario of those requirements
- [ ] 6.2 Save a copy before replacing, keep five, and stop if it can't be saved (D13). Verify with unit tests for the count and the failure, and that the import reads the copy
- [ ] 6.3 The automatic closing time as a record. Verify with a unit test
- [ ] 6.4 Turn sync off at the start of a data reset, and add the sentence to its dialog. Verify with a unit test of the dialog's text with sync on and off

## 7. Settings and wording

- [ ] 7.1 The "Sync with iCloud" card, with every status, "Show in Finder" and "Delete from iCloud…". Verify with a unit test of the status texts, and by looking at each state in light and dark
- [ ] 7.2 The dialogs "Which sidebar do you want to use?" and the one that confirms deleting. Verify their keys with unit tests: Esc cancels, and only a click deletes
- [ ] 7.3 Remove the note from the New Profile dialog, with its string. Verify by opening the dialog
- [ ] 7.4 Leave the sync switch out of the export by name. Verify the export's test of preferences keys passes
- [ ] 7.5 Sync the string catalog. Verify `scripts/check-localization.sh` passes

## 8. The whole of it

- [ ] 8.1 A runtime test with `FolderTransport`: a sidebar arrives from the folder, a tab closed in it closes here, one closed here is removed there, and both survive a relaunch. Verify it passes locally
- [ ] 8.2 Measure applying 500 records in a batch and the time added to a launch with sync on. Verify no visible stall, and note the figures in the pull request
- [ ] 8.3 By hand, two Macs or two accounts' worth of data on signed builds: each requirement of `icloud-sync` that needs iCloud, including offline, signed out, another account and deleting. Verify with a checklist in the pull request saying what ran where
- [ ] 8.4 Write ADR 011, "Sync through CloudKit" (D1, D4, D5, D7 and what they rejected), and add it to the index. Update `docs/product.md`: "No sync yet", syncing favorites and profiles where Arc didn't, and the New Profile dialog. Add sync to `docs/native-window.md`, with its traps. Verify the links resolve
- [ ] 8.5 Add a Changie fragment. Verify `changie batch auto --dry-run` shows it

## Workflow follow-up

- The author deploys the CloudKit schema to Production before the release.
- After the merge: a dry-run release, installed over the last release (no keychain question, permissions kept) and on a clean account, before the real one.
- Sync the delta specs into `openspec/specs/`, then delete this change's folder.
