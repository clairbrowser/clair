# Design

## Context

See proposal.md for why. What shapes the approach, read in Clair's code and in Chromium's source with the patches applied:

- **Onboarding needs nothing.** `clair::StartOnboarding()` marks it unfinished when `first_run::IsChromeFirstRun()` is true, which is when the data folder has no `First Run` file. A missing data folder is a first run.
- **Data lives in several places.** The data folder (`~/Library/Application Support/Clair`), the caches (`~/Library/Caches/Clair`), `ClairUI`'s and Sparkle's preferences (the `com.clairbrowser.clair` domain), the "Clair Safe Storage" keychain item, and web apps in `~/Applications/Clair Apps.localized`. Clair has no `keychain-access-groups` entitlement, so Chromium's features that keep keys in such a group aren't expected to leave items of their own.
- **Files are in use until late.** Profiles, Local State and the stores write during teardown. `ChromeBrowserMainParts::PostDestroyThreads` resets `browser_process_`, then calls `browser_shutdown::ShutdownPostThreadsStop`, the last I/O in `//chrome/browser`.
- **Shutdown has a deadline.** `shutdown_watchdog_mac.cc` kills a release build whose teardown takes over 10 seconds. Deleting gigabytes there could be cut off.
- **Chromium already has a wipe**, for administrator downgrades (`chrome/browser/downgrade/`). It renames data to `*.CHROME_DELETE` at shutdown, and `DowngradeManager::DeleteMovedUserDataSoon` deletes such folders in the background at every launch, beside the data folder and inside it, and beside the disk cache folder when that preference is set.

## Goals / Non-Goals

**Goals:**
- Never delete a file that Clair has open, and never delete anything a later launch made.
- No state in which an ordinary quit deletes data.
- Reuse Chromium's sweep of leftovers rather than write one.

**Non-Goals:**
- Secure erasure. Deleting the keychain item does leave what was encrypted with it, such as cookies, unreadable in any copy that remains.
- A custom `--disk-cache-dir`, which Clair never sets.

## Decisions

### D1. The wipe runs at the end of shutdown, in the engine

`ClairHost` gains `-deleteAllDataAndQuit`. It records the request in memory and quits. A new hook patch, `data-reset.patch`, calls `clair::DeleteDataIfRequested()` in `ChromeBrowserMainParts::PostDestroyThreads`, right after `ShutdownPostThreadsStop`. All logic is in `engine/overlay/chrome/browser/clair/clair_data_reset.{h,mm}`. `BrowserProcess` and Local State are gone by then, so what the wipe needs (D3, D5) is worked out when the request is made.

*Alternatives:*
- *Wipe at the next launch, from a marker file.* The data would stay on the disk until a launch that may never come, after the user was told it's deleted.
- *Wipe from `ClairUI`, or a script that waits for Clair to exit.* It would duplicate the engine's knowledge of its folders, and CLAUDE.md prefers a patch over working around Chromium.
- *Delete each profile with `DeleteProfileHelper`.* It creates a new profile when the last goes, and leaves Local State, preferences and the keychain.

### D2. The quit can't be refused, and a request doesn't outlive it

`-deleteAllDataAndQuit` does nothing if Clair is already quitting. Otherwise it:
1. clears `prefs::kRestartLastSessionOnShutdown`, so an earlier cancelled relaunch can't reopen Clair;
2. cancels every download (`DownloadCoreService::CancelAllDownloads`), since `-tryToTerminateApplication` asks about them;
3. records the request and calls `chrome::ExitIgnoreUnloadHandlers()`, which skips `beforeunload` prompts and reaches `-terminate:` with no sender, so the quit dialog doesn't ask;
4. once that returns, drops the request if `browser_shutdown::IsTryingToQuit()` is false, as `-relaunch` does.

Step 4 matters most: a request left behind would turn the next ordinary Cmd+Q into a wipe. The request is never written to disk, so a crash drops it too.

### D3. Rename first, then delete in another process

The wipe renames `Clair` to `Clair.CHROME_DELETE` in the same folder, and the cache folder the same way, with a unique name if one exists (`downgrade::GetTempDirNameForDelete`, `MoveWithoutFallback`). A rename is one quick step whatever the size, and from then on a launch finds no data folder. It then starts `/bin/rm -rf --` on the renamed folders as a process that outlives Clair, so the data goes without another launch and the watchdog has nothing to cut off.

If `rm` doesn't finish, `DeleteMovedUserDataSoon` deletes the data folder's leftovers at the next launch. It finds the caches' only when the disk cache preference is set, which it isn't, so the overlay posts the same kind of background task for `Clair*.CHROME_DELETE` in `~/Library/Caches`.

If the data folder can't be renamed, or is a symbolic link, where a rename would move only the link, its contents move to `Clair.CHROME_DELETE` inside it (`downgrade::MoveContents`), which the sweep also covers. If that fails too, the wipe logs it and stops before D4, so data that stays can still be decrypted.

*Alternative: call `DowngradeManager::ProcessDowngrade`.* It leaves `First Run` behind, so onboarding wouldn't show, and it `CHECK`s that a downgrade was found.

### D4. Then preferences and the keychain item

After the rename, the wipe removes the `com.clairbrowser.clair` preferences domain and synchronizes it, and deletes the keychain item by service and account name through `crypto::apple::KeychainV2::ItemDelete`, with the names `KeychainPassword` gives. All of `ClairUI`'s windows are gone, so nothing writes a preference afterwards. With `--use-mock-keychain` the keychain is left alone. A failure here is logged and doesn't stop the rest.

Sparkle's cache, `~/Library/Caches/com.clairbrowser.clair`, stays: the installer works from it as Clair quits, and it holds no browsing data.

### D5. Web apps go before the quit's end

For each profile in `ProfileAttributesStorage`, loaded or not, the wipe calls `web_app::internals::DeleteAllShortcutsForProfile`, which deletes only apps made from the current data folder and takes them out of the login items. The profiles' paths are collected with the request, and the calls run in `DeleteDataIfRequested()` before the rename. If that function turns out to need a running browser, the calls move to a blocking task before the quit.

### D6. Another data folder keeps the shared things

Preferences and the keychain item belong to the bundle, not to the data folder. When `chrome::DIR_USER_DATA` isn't `chrome::GetDefaultUserDataDirectory`, the wipe skips D4. Without this, resetting a copy started by `scripts/run-local.sh` or `tests/probe/launch-clair.sh` would take the author's own settings and logins. The cache folder comes from `chrome::GetUserCacheDirectory`, which is the data folder itself when that is outside Application Support, and is then not renamed twice.

### D7. The interface

- `AdvancedSettingsView` gains a last `Section`, laid out as "More Settings…" is (`CenteredButtonRowStyle`), with the identifier `clair.deleteAllDataButton`.
- `DataResetDialog`, beside `QuitConfirmation`, builds the page and shows it on the Settings window's `ClairDialogPresenter`, once at a time. Its answer calls the host.
- `ClairDialogButton.Role` gains a destructive role that isn't a default: red, no key cap, no Return, answering `.accepted` on a click. With no default button, the dialog's first focus goes to Cancel. Today's destructive default, as in the quit dialog, doesn't change.

*Alternative: typing a word to confirm, as deleting a profile asks for its name.* There is no name to type here, and a click on a red button in a dialog behind an Advanced setting is deliberate enough.

### D8. Testing

- **Unit tests:** the card and its action; the dialog's wording and buttons; Return doing nothing and a click answering; Cancel leaving `FakeHost` uncalled; the dialog not stacking.
- **Runtime tests (`DataResetTests`):** hosted runners only, as the suite deletes Clair's data. One launch covers most of the spec: a second profile, a changed setting, "Warn before quitting" on, a page with `beforeunload` and a slow download, then the reset. The test checks the folders, the preferences and the keychain item, and that the next launch shows onboarding. A second test resets a copy with `--user-data-dir` and finds the default folder, preferences and keychain item untouched. A third puts a `Clair.CHROME_DELETE` folder in both places and finds it gone after a launch.
- **By hand, on a signed build:** the keychain item goes without a prompt, and a waiting update installs through a reset. Ad hoc builds can't show the first.

## Risks / Trade-offs

- [A bug deletes the wrong folder] → Paths come only from `DIR_USER_DATA` and `GetUserCacheDirectory`, the wipe refuses an empty path, a root or the home folder, and the runtime test with `--user-data-dir` guards the default folder.
- [Deleting the keychain item raises a macOS prompt] → Checked first on a signed build (task 1.1). If it does, the item stays and is reused: its key protects nothing once the data is gone. The spec's keychain line would then change, with the author's agreement.
- [Chromium's quit-with-apps check refuses the quit] → D2 step 4 drops the request. Chromium keeps its "silent exit" type for that run, so the next quit wouldn't show `beforeunload` prompts. Accepted: it needs a running packaged app.
- [A user force quits Clair in the second between the click and the rename] → Their data stays and the next launch shows it, so they can reset again.
- [Removing the preferences domain also removes a language chosen for Clair in System Settings, so onboarding shows in the system's language] → Accepted as part of a reset.
- [`rm` is still running when the user launches Clair] → It works on renamed folders only, which a launch never uses.
- [`shutdown_watchdog` or the downgrade helpers change in a Chromium update] → The overlay stops compiling or the runtime test fails, in the engine update's own pull request.

## Migration Plan

The engine and the app land in one pull request. Nothing stored changes format. Rolling back removes the button; `*.CHROME_DELETE` folders are still swept by Chromium, apart from one in `~/Library/Caches`.
