# Design

## Context

See proposal.md for why. What shapes the approach, read in Clair's code and in Chromium's source with the patches applied:

- **Onboarding needs nothing.** `clair::StartOnboarding()` marks it unfinished when `first_run::IsChromeFirstRun()` is true, which is when the data folder has no `First Run` file. A missing data folder is a first run.
- **Data lives in several places.** The data folder (`~/Library/Application Support/Clair`), the caches (`~/Library/Caches/Clair`), `ClairUI`'s and Sparkle's preferences (the `com.clairbrowser.clair` domain), the "Clair Safe Storage" keychain item, and web apps in `~/Applications/Clair Apps.localized`. Clair has no `keychain-access-groups` entitlement, so Chromium's features that keep keys in such a group aren't expected to leave items of their own.
- **Files are in use until late.** Profiles, Local State and the stores write during teardown. `ChromeBrowserMainParts::PostDestroyThreads` resets `browser_process_`, then calls `browser_shutdown::ShutdownPostThreadsStop`, the last I/O in `//chrome/browser`.
- **Shutdown has a deadline.** `shutdown_watchdog_mac.cc` kills a release build whose teardown takes over 10 seconds. Deleting gigabytes there could be cut off.
- **Chromium already has a wipe**, for administrator downgrades (`chrome/browser/downgrade/`). It renames data to `*.CHROME_DELETE` at shutdown, and `DowngradeManager::DeleteMovedUserDataSoon` deletes such folders in the background at every launch (D3).

"Findings" below records what the read-only checks of tasks 1.2 and 1.3 found, with the files they rest on.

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

`ClairHost` gains `-deleteAllDataAndQuit`. It arms a request, a flag in memory, and quits. A new hook patch, `data-reset.patch`, adds two calls:

- `clair::DeleteDataIfRequested()` in `ChromeBrowserMainParts::PostDestroyThreads`, right after `ShutdownPostThreadsStop`, where the wipe runs.
- `clair::DropDataReset()` in `browser_shutdown::SetTryingToQuit` when it's given false, which disarms the request (D2).

All logic is in `engine/overlay/chrome/browser/clair/clair_data_reset.{h,mm}`. `BrowserProcess`, Local State and the thread pool are gone when the wipe runs, so it uses none of them: only paths, file calls, preferences and the keychain. It may block (F3).

The wipe's order puts what matters most first, since the shutdown watchdog may end Clair at any step after 10 seconds: rename the folders and start the delete (D3), preferences (D4), web apps (D5), keychain item (D4). The last two call other processes and have no time limit of their own.

*Alternatives:*
- *Wipe at the next launch, from a marker file.* The data would stay on the disk until a launch that may never come, after the user was told it's deleted.
- *Wipe from `ClairUI`, or a script that waits for Clair to exit.* It would duplicate the engine's knowledge of its folders, and CLAUDE.md prefers a patch over working around Chromium.
- *Delete each profile with `DeleteProfileHelper`.* It creates a new profile when the last goes, and leaves Local State, preferences and the keychain.

### D2. The quit asks nothing, and a request doesn't outlive it

On a confirmed reset, `ClairUI` first lets the dialog end its sheet and closes the Settings window, then calls the host. Chromium closes its browser windows as it quits but knows nothing of Settings (F8), which would otherwise stay on screen, live, until the process ends.

`-deleteAllDataAndQuit` does nothing if Clair is already quitting. Otherwise, in a task of its own, so no window closes under its own callback, it:

1. clears `prefs::kRestartLastSessionOnShutdown`, so an earlier relaunch can't reopen Clair;
2. cancels the downloads in progress of every loaded profile and of each one's off-the-record profiles (`GetAllOffTheRecordProfiles()`), through each profile's `DownloadCoreService::CancelDownloads`. `CancelAllDownloads` skips the off-the-record ones (F6);
3. arms the request;
4. quits with the calls `-tryToTerminateApplication` ends with, after its questions: `chrome::MarkAsCleanShutdown()`, `browser_shutdown::OnShutdownStarting(kSilentExit)`, `chrome::OnClosingAllBrowsers(true)`, `chrome::CloseAllBrowsersAndQuit()`. The silent exit skips `beforeunload` prompts and each window's own warnings, as it does in `ExitIgnoreUnloadHandlers()`, and the same calls quit when no browser window is open (F10);
5. disarms the request if `browser_shutdown::IsTryingToQuit()` is false afterwards.

It doesn't use `chrome::ExitIgnoreUnloadHandlers()`, which goes through `-terminate:` and so through `-tryToTerminateApplication`. That asks about downloads, and a download that is moving to its final name can't be cancelled and still counts (F6). It can also refuse to quit while a packaged app's window is open.

A request left armed would turn a later Cmd+Q into a wipe, so it's disarmed on every way a quit can end early:

- **In the call:** step 5.
- **Later:** every cancellation on macOS ends in `SetTryingToQuit(false)` (F7), which D1's second hook watches. That covers ones a later Chromium adds too.
- **A crash or a forced quit:** the request is never written to disk.

### D3. Rename first, then delete in another process

The wipe renames `Clair` to `Clair.CHROME_DELETE` in the same folder, and the cache folder the same way, with a unique name if one exists (`downgrade::GetTempDirNameForDelete`, `MoveWithoutFallback`). A rename is one quick step whatever the size, and from then on a launch finds no data folder, or an empty one (F11). The wipe reads `DIR_USER_DATA` once, before the rename: looking the path up can create the folder again.

It then starts `/bin/rm -rf --` on the renamed folders with `base::LaunchProcess`, which outlives Clair, so the data goes without another launch and the watchdog has nothing to cut off. The launch:

- maps standard output and standard error to `/dev/null` through `fds_to_remap`. `LaunchProcess` already opens standard input from there, but passes the other two on, and an `rm` holding them would keep a test harness or a script reading Clair's output waiting;
- sets `new_process_group`, so a signal to Clair's group doesn't stop it.

**What's left over.** If `rm` doesn't finish, the next launch does it. `DeleteMovedUserDataSoon` covers the data folder's leftovers, beside it and inside it. It covers the caches' only when the disk cache preference is set, which it isn't, so `StartNativeLayer` posts a task of the same kind (`clair::FinishInterruptedReset`) for the caches of the data folder in use, in the folder that holds them and inside it. It deletes only the names a reset gives: for `Clair`, `Clair.CHROME_DELETE` and `Clair (N).CHROME_DELETE`, and not `Clair Test.CHROME_DELETE`, which is another folder's.

**When Clair is stopped between the rename and the end of the wipe**, as by the watchdog, the preferences, web apps or keychain item may be left. The wipe writes an empty file beside the data folder, `Clair.RESET_PENDING`, once the folder has moved, and deletes it at the end. A launch that finds it deletes them before `ClairUI` starts and reads its preferences. It deletes the file first, so it never runs twice and reaches what the user has made since, and it does nothing when the data folder has a `First Run` file: that folder has been in use, as one put back from a backup, and needs its key.

**When another Clair has taken the data folder.** Chromium lets go of its single-instance lock before the wipe runs, so an executable started directly could take the folder in between. The wipe takes the lock itself, as a launch does, by making `SingletonLock` in the folder. If that fails, the folder is in use again, and the wipe logs it and deletes nothing.

**When the folder can't be renamed**, or is a symbolic link, or the default path is one that leads to it, where a rename would move only the link and leave the next launch a folder it can't create, its contents move to `Clair.CHROME_DELETE` inside it (`downgrade::MoveContents`), which the sweep also covers. The call excludes names ending in `.CHROME_DELETE` and nothing else, so `First Run` moves too. The exclusion can't be empty here: `MoveContents` would move its target into itself, over and over (F5). If this fails too, the wipe logs it and stops there, so data that stays can still be decrypted.

*Alternative: call `DowngradeManager::ProcessDowngrade`.* It leaves `First Run` behind, so onboarding wouldn't show, and it `CHECK`s that a downgrade was found.

### D4. Preferences and the keychain item

The wipe removes the `com.clairbrowser.clair` preferences domain and synchronizes it. Nothing writes to it afterwards: the main run loop has ended, so no AppKit or SwiftUI event runs, the browser windows are closed, and D2 closed Settings (F8). Removing the domain posts `UserDefaults.didChangeNotification`, whose one observer only reads.

It deletes the keychain item last, by class, service and account, with the names `KeychainPassword` gives. With `--use-mock-keychain` it's left alone. It goes in two steps:

1. `crypto::apple::KeychainV2::ItemDelete` (`SecItemDelete`).
2. When that fails with `errSecInvalidOwnerEdit` (-25244), as it does when Clair was moved since it made the item, `KeychainV2::ItemCopyMatching` finds the items with `kSecReturnRef` and `kSecMatchLimitAll`, and `SecKeychainItemDelete` deletes each. The search never asks for `kSecReturnData`: reading the password is what macOS may ask the user about. `SecKeychainItemDelete` is deprecated and `KeychainV2` doesn't wrap it, so the call sits between pragmas that turn off `-Wdeprecated-declarations`.

`errSecItemNotFound` (-25300) in either step means the item is gone, and counts as success. Any other failure is logged and doesn't stop the rest.

Both steps run under `crypto::apple::ScopedKeychainUserInteractionAllowed(false)`, Chromium's scope for `SecKeychainSetUserInteractionAllowed`, so a call that would need the user, for a password or to unlock the keychain, fails at once and can't hold up the teardown until the watchdog's 10 seconds run out. If that mode can't be turned on, the item is left and that's logged. `kSecUseAuthenticationUIFail` isn't used: it's a key of a `SecItem` query, and `SecKeychainItemDelete` takes none.

**What stays in the Library.** Sparkle's cache, `~/Library/Caches/com.clairbrowser.clair`, stays: the installer works from it as Clair quits. `~/Library/HTTPStorages/com.clairbrowser.clair` stays with it. macOS keeps it for requests the app makes outside Chromium, and only Sparkle makes any (`ClairUI` has no `URLSession`), so it holds the network state of update checks and nothing the user browsed.

### D5. Web apps

The wipe goes through the bundles in `~/Applications/Clair Apps.localized` (`web_app::GetChromeAppsFolder`, `BundleInfoPlist::GetAllInPath`), and for each one made from the data folder being reset, takes it out of the login items (`WebAppAutoLoginUtil`) and deletes it. It removes the folder itself when no app is left, since asking for its path creates it.

It doesn't use `DeleteAllShortcutsForProfile`, for two reasons (F1, F2):

- It misses nearly every web app. Clair's are made for all profiles at once and name no profile, so a search by profile never finds them.
- Its check of the data folder compares the start of two strings, so a reset of `…/Clair` would also match apps made from `…/Clair Test`.

The wipe instead reads the bundle's `CrAppModeUserDataDir`. Despite its name, that isn't the data folder but one below it: `<data folder>/-/Web Applications/<app>` for an app made for all profiles, and `<data folder>/<profile>/Web Applications/<app>` for one made for a single profile. So a bundle matches when the data folder equals that path or is its parent by `base::FilePath::IsParent`, which compares whole components: `Clair` is never a parent of anything in `Clair Test`. It compares the path as Chromium gives it, its resolved form and, when the folder is the default one (D6), the default path as Chromium names it, since the web apps made in an ordinary launch hold that one. All are worked out before the rename. The match needs only the bundle's own file, so it works after the data folder has been renamed, and the renames always come first (D1).

### D6. Another data folder keeps the shared things

Preferences and the keychain item belong to the bundle, not to the data folder. The wipe skips D4 unless `chrome::DIR_USER_DATA` is the folder `chrome::GetDefaultUserDataDirectory` gives. Without this, resetting a copy started by `scripts/run-local.sh` or `tests/probe/launch-clair.sh` would take the author's own settings and logins.

The two are compared after both go through `base::MakeAbsoluteFilePath`, before the rename, while the folder exists. Chromium resolves a folder given with `--user-data-dir` and not the default one, so as plain strings the same folder could differ when the home folder or the Library is reached through a link. If either can't be resolved, the folder counts as another one, which keeps the shared things. The launch's sweep (D3) needs no such check: each folder deletes only what was moved from its own cache.

The cache folder comes from `chrome::GetUserCacheDirectory`, which is the data folder itself when that is outside Application Support, and is then not renamed twice.

### D7. The interface

- `AdvancedSettingsView` gains a last `Section`, laid out as "More Settings…" is (`CenteredButtonRowStyle`), with the identifier `clair.deleteAllDataButton`.
- `DataResetDialog`, beside `QuitConfirmation`, builds the page and shows it on the Settings window's `ClairDialogPresenter`, once at a time. Its answer calls the host.
- `ClairDialogButton.Role` gains a destructive role that isn't a default: red, no key cap, no Return, answering `.accepted` on a click. With no default button, the dialog's first focus goes to Cancel. Today's destructive default, as in the quit dialog, doesn't change.

*Alternative: typing a word to confirm, as deleting a profile asks for its name.* There is no name to type here, and a click on a red button in a dialog behind an Advanced setting is deliberate enough.

### D8. Testing

- **Unit tests:** the card and its action; the dialog's wording and buttons; Return doing nothing and a click answering; Cancel leaving `FakeHost` uncalled; the dialog not stacking; the Settings window closed before the host is called.
- **Runtime tests (`DataResetTests`):** hosted runners only, as the suite deletes Clair's data. One launch covers most of the spec: a second profile, a changed setting, "Warn before quitting" on, a page with `beforeunload`, and a slow download in a normal and in an incognito window, then the reset. A second test resets a copy with `--user-data-dir` and finds the default folder, preferences and keychain item untouched. A third puts a `Clair.CHROME_DELETE` folder in both places and finds it gone after a launch.
- **By hand, on a signed build:** the keychain item goes without a prompt, and a waiting update installs through a reset.

**A real first run.** The harness passes `--no-first-run` to every launch, and `--force-first-run` shows onboarding whatever is on the disk, so neither tests a reset. `Harness.swift` gains an option on `launchArguments()` and `start()` that leaves `--no-first-run` out and adds nothing. A launch with `--no-first-run` also never writes `First Run`, so the next launch without it would be a first run even if the reset deleted nothing. The test therefore writes that file before its first launch, as an existing user has, and checks it's gone. The launch after the reset passes `searchSuggestions: true`, since the harness otherwise writes a `Preferences` file into the new data folder first.

**The real keychain.** The full reset test runs with `defaultDataDirectory: true`, which leaves `--use-mock-keychain` out (F9), and checks that the item exists before the reset and is gone after it. It launches one copy of the app throughout: hosted builds are signed ad hoc, so macOS takes a differently built copy, such as the update tests', for another app, and would ask before letting it read the item.

**Waiting.** The renamed folders are deleted by a process that outlives Clair. The tests wait for Clair's process to end, check at once that `Clair` itself is gone, then poll with `Harness.wait(for:until:)` until no `Clair*.CHROME_DELETE` is left. The leftovers test opens a page that loads, so the sweep starts early, and polls for longer than 3 minutes, the longest a launch holds its background tasks back (F4).

## Findings

Read in Chromium's source with Clair's patches applied, and in Clair's repository. Nothing was built or run.

**Task 1.2: web apps**

- **F1. Where `DeleteAllShortcutsForProfile` can run.** It can run in `PostDestroyThreads`. It and what it calls use `PathService`, files, `LSSharedFileList` for login items, and the resource bundle, none of which needs `BrowserProcess` or the thread pool. `GetChromeAppsFolder` posts a UI task to set the folder's icon the first time it's called. The task runner still exists then (`BrowserTaskExecutor::Shutdown` comes later, in `content_main_runner_impl.cc`), and the task never runs. The login items call waits for a macOS service with no time limit, so it comes after the rename.
- **F2. What it matches.** It doesn't filter strictly. `IsForProfile` compares only the profile folder's name, such as "Default", and `IsForCurrentUserDataDir` is a plain string prefix check, with no separator (`bundle_info_plist.mm`). A reset of a throwaway folder would spare the default folder's apps unless its path is the start of the default one's, and a reset of the default folder could delete those of a folder whose name starts with "Clair". Web apps are also made with `is_multi_profile` set (`os_integration_manager.cc`, `web_app_shortcut.cc`), and such a bundle has no profile key, so the function skips it. D5 replaces it.

**Task 1.3: the downgrade helpers, blocking, and the quit**

- **F3. Build and blocking.** `chrome/browser/downgrade/BUILD.gn` sets no `visibility`, and `//chrome/browser`, where the overlay compiles, already depends on its `:impl` target. `BrowserMainLoop::ShutdownThreadsAndCleanUp` calls `PermanentThreadAllowance::AllowBlocking()` before `PostDestroyThreads`, so renames, moves and `LaunchProcess` need no `ScopedAllowBlocking`, whose friend list doesn't name Clair. The watchdog's 10 seconds run from the start of teardown to the end of `~ChromeBrowserMainParts`, so they include the wipe.
- **F4. The launch's sweep.** `DeleteMovedUserDataSoon` runs on macOS at every launch that reaches the end of `PreMainMessageLoopRunImpl`: `enable_downgrade_processing` is on for every platform but Android and ChromeOS, and no preference or downgrade is checked. It's a best-effort task, held until Chromium counts start-up as complete: when the first visible tab has loaded, 5 seconds without a visible tab, as while onboarding shows, or 3 minutes at most. Nothing in it is random. The 3 minutes are a fixed cap for a page that never finishes loading, not a usual wait. With a page that loads, as the leftovers test opens, the sweep should start within seconds, so the test should add little to its job; only a failing run polls to the end. The caches' sweep (D3) is held back by the same fence.
- **F5. `MoveContents` and `First Run`.** The list that keeps `First Run` is in `MoveUserData`, not in `MoveContents`, so the latter moves it. An empty exclusion is safe only for a target outside the source. With the target inside, its rename into itself fails, and the function then recurses into it without end.
- **F6. Downloads.** `CancelAllDownloads` goes through `GetLoadedProfiles()`, which has no off-the-record profiles, while `BlockingShutdownCountAllProfiles()` and the Mac's quit question count them. `DownloadItemImpl::Cancel` changes the state at once, except for a download in `COMPLETING_INTERNAL`, which ignores it and still reads as in progress. The count can't be relied on to be 0 straight after cancelling, so D2 goes round the question. Such a download finishes or stops with the quit.
- **F7. Cancelled quits.** Chromium on the Mac has no `NSTerminateLater` and no `replyToApplicationShouldTerminate:`; `-applicationShouldTerminate:` isn't supported (`chrome_browser_application_mac.mm`). A quit is cancelled by `BrowserCloseManager::CancelBrowserClose` or by staying on a page in a `beforeunload` dialog (`javascript_app_modal_dialog_cocoa.mm`), both possibly long after the call that started it, and by Clair's own `-relaunch`. All three reach `SetTryingToQuit(false)`. With a silent exit and D2's calls none of them is expected; the hook is there in case.

**Extra checks**

- **F8. `ClairUI`'s windows.** `HandleAppExitingForPlatform` closes Chromium's widgets and posts `NSApplicationWillTerminateNotification`. Nothing closes Settings or About, and `ClairUI` doesn't observe the notification. `@AppStorage` writes only when a control changes, and no event runs after the main loop, so nothing could rewrite the domain after D4 even with Settings open. Closing it first is for the user's sake, and leaves no live control while Clair quits.
- **F9. Hosted test builds.** `quality.yml` packages with no `--identity`, so `package.sh` signs ad hoc. `AppTests.testUsesClairsDataDirectoryAndKeychainItem` already runs there with the real keychain, and passes in the merge queue without a prompt. The harness deletes the item with `/usr/bin/security` between tests, though it ignores the result. So creating the item is proven, and deleting it from Clair itself is expected to work; task 4.2 is its first proof. A prompt there couldn't be answered, but wouldn't hang the run: the watchdog ends Clair and the test fails on the item still being there.

- **F10. D2's quit, with and without windows.** `OnShutdownStarting(kSilentExit)` is the call `ExitIgnoreUnloadHandlers()` makes, and `BrowserCloseManager` then closes every window without running `beforeunload`. The first type set in a run stays, so an earlier one would win, but the only other one the Mac's interface sets, `kWindowClose`, comes from the last window closing in a quit that is already under way. With no window open, `CloseAllBrowsers()` goes straight to `ShutdownIfNoBrowsers()`. Both ways end in `OnAppExiting()`, where `AppController` lets go of what keeps Clair running, so the main loop ends and the normal teardown runs, `PostDestroyThreads` included. `IsTryingToQuit()` stays true throughout, so step 5 doesn't disarm the request.

**Found by the runtime test**

- **F11. An empty data folder comes back.** As the browser exits, `CodeSignCloneManager` starts a helper that outlives it (`--type=code-sign-clone-cleanup`) to delete the app's temporary clone. At its start it runs `InitializeUserDataDir()` (`chrome_main_delegate.cc`), which creates the data folder when it's missing, after the wipe has moved it. The helper writes nothing there, so the folder stays empty. With no `First Run` file, the next launch is still a first run and shows onboarding, so this is accepted rather than patched: the helper looks the folder up in several more places, and each would need the patch. The runtime test fails on anything inside the folder.

## Risks / Trade-offs

- [A bug deletes the wrong folder] → Paths come only from `DIR_USER_DATA` and `GetUserCacheDirectory`, the wipe refuses an empty path, a root, the home folder, `~/Library/Application Support`, `~/Library/Caches` and any folder that holds one of them, which `--user-data-dir` accepts, and the runtime test with `--user-data-dir` guards the default folder.
- [Deleting the keychain item raises a macOS prompt] → It doesn't (task 1.1, macOS 27.3). A small stand-in executable, with the identifier, designated requirement, entitlements, signing flags and team of the released 0.7.2 app, made an item in the login keychain and deleted it with `SecItemDelete` by class, service and account. It succeeded in about 15 ms with keychain prompts turned off (`SecKeychainSetUserInteractionAllowed(false)`) and with them allowed, and also after another build replaced the executable at the same path, as an update does. The item had a throwaway name, and the keychain was unlocked. Task 6.1 then checked the whole app, signed with the Developer ID: the reset quit in 2.3 s and the item was gone. The delete is still the wipe's last step, so it can't hold up the rest.
- [`SecItemDelete` refuses the item when Clair was moved since it made it] → Found in task 1.1. From any path but the one the item was made at, as when Clair first ran from its disk image, the same signed executable can read the item, but deleting it fails with `errSecInvalidOwnerEdit` (-25244), without a prompt. D4's second step covers it: deleting the item by its reference with `SecKeychainItemDelete` worked in the same case, with prompts turned off, and in Clair itself, signed with the Developer ID and started from another path than the one that made the item.
- [`SecKeychainItemDelete` is deprecated, and a later macOS may drop it] → Only a Clair that was moved needs it. Without it, the item stays and its key protects nothing once the data is gone.
- [The login keychain is locked when the wipe runs] → Prompts are turned off (D4). Checked on a throwaway keychain file with an unsigned executable: with the keychain locked, `SecItemDelete` deleted the item in under 10 ms, from the path that made it and from another one, and nothing waited.
- [Something still stops the quit after it began] → The request is disarmed (D2). Chromium keeps its "silent exit" type for that run, so the next quit wouldn't show `beforeunload` prompts. Accepted: no way to get there is known.
- [D2 copies the last lines of `-tryToTerminateApplication`, which a Chromium update may change] → They are four public functions, and the runtime test quits through them.
- [The hook in `SetTryingToQuit` runs on every cancelled quit] → It only clears a flag.
- [A user force quits Clair, or logs out, between the click and the rename] → Their data stays and the next launch shows it, so they can reset again.
- [Removing the preferences domain also removes a language chosen for Clair in System Settings, so onboarding shows in the system's language] → Accepted as part of a reset.
- [`rm` is still running when the user launches Clair] → It works on renamed folders only, which a launch never uses.
- [`shutdown_watchdog` or the downgrade helpers change in a Chromium update] → The overlay stops compiling or the runtime test fails, in the engine update's own pull request.

- [Another data folder used with the real keychain loses its key when the default one is reset] → Accepted. The item belongs to the bundle (D6), the spec has the reset delete it, and only a launch by hand with `--user-data-dir` and without `--use-mock-keychain` makes such a folder.
- [Clair crashes between the rename and the end of its process] → The data is gone, as the user asked: the browser had shut down by then, which is the point the reset waits for (D1).
- [A Clair started directly between the rename and the end of the wipe keeps a new data folder, but may lose preferences or the key it just read] → Accepted. It takes starting the executable by hand in well under a second, since macOS doesn't open a second copy while the first is quitting.

## Migration Plan

The engine and the app land in one pull request. Nothing stored changes format. Rolling back removes the button; `*.CHROME_DELETE` folders are still swept by Chromium, apart from one in `~/Library/Caches`.
