# Design

## Context

See proposal.md for why, and `specs/onboarding/spec.md` for the behavior.

**What a first run does today.** Chromium's `first_run::IsChromeFirstRun()` is true on the launch that creates the data folder's `First Run` file, and false with `--no-first-run`; `--force-first-run` makes it true. `no-first-run-page.patch` took away the tab ungoogled-chromium opened, so a first run opens one empty browser window. Every test launcher passes `--no-first-run`: the runtime suite's `Harness.swift`, `tests/probe/launch-clair.sh`, `scripts/run-local.sh` and `scripts/engine/smoke-test.sh`. One runtime test, `AppTests.testLaunchWithoutTheFirstRunPage`, overrides it with `--force-first-run`.

**When `ClairUI` starts.** `native-layer-hook.patch` starts it once the main menu is built, before Chromium loads a profile or opens a window. So `ClairUI` runs in time, but the host can't list profiles yet.

**What Chromium has for a launch with no window.** `StartupBrowserCreator` treats `--no-startup-window` as a silent launch at three places, and on macOS the app stays running with no window. `AppController`'s `applicationShouldHandleReopen:hasVisibleWindows:` opens a window when a Dock click finds none. Browser windows are created through `GetBrowserWindowCreationStatusForProfile` (`chrome/browser/ui/browser_window/public/create_browser_window.h`).

**What the import needs.** `ImportFlow` and `ImportCoordinator` know nothing of a window. `ImportDialog.page(for:)` turns the flow's step into a `ClairDialogPage`, whose content views (`SourceCards`, `DetailsView`, `ExtensionsList`, `ProgressStep`, `SummaryView`) are SwiftUI and private to `ImportDialog.swift`. `ImportDialog.requestAccess` and `chooseSafariFile` attach their panels to any `NSWindow`. In the engine, `ClairImport::WriteToday` (`clair_importer.mm`) needs a window group: with none open it skips the plan's Today tabs as `importFailed`. Everything else it writes, profiles, Spaces, pins, favorites, bookmarks, history and extensions, needs no window.

**The picker.** `LocationBarPicker` takes its size from its container and writes `ToolbarPreference` (`ClairShowsToolbar` in `UserDefaults`), which a window reads when it's made.

**Languages.** Clair ships English and 12 languages (`"supported"` in `native/ClairUI.xcodeproj/project.xcproj`). A string a language hasn't translated has no entry in the catalog (`skip_untranslated_strings` in `crowdin.yml`), so the compiled language folder lacks its key.

## Goals / Non-Goals

**Goals:**
- One state, "onboarding unfinished", that both the engine and `ClairUI` act on, kept with the data folder.
- One description of the import's steps, drawn by the import dialog and by onboarding.
- An invariant the engine enforces at one place: no browser window while onboarding is unfinished.
- Every test launch that doesn't ask for onboarding stays clear of it.

**Non-Goals:**
- Resuming onboarding at the screen the user left.
- Applying the window layout rules of `adopt-idiomatic-appkit-window` (ADR 0005): they are the browser window's. Onboarding is a SwiftUI window, as Settings and About are.
- A hidden browser window behind onboarding (see D3's alternatives).

## Decisions

### D1. "Onboarding unfinished" is a Local State preference the engine owns

A boolean in Local State, registered through `clair::RegisterLocalStatePrefs` with Clair's other preferences, false by default. New overlay code, `clair_onboarding.{h,mm}`, sets it during startup when `first_run::IsChromeFirstRun()` is true, and clears it when `ClairUI` reports Get Started.

Local State is one file for the whole data folder, beside the profile folders, so creating and deleting profiles doesn't touch it. A data folder from an earlier Clair never has a first run under the new engine, so the preference stays false. `--no-first-run` keeps it false, and `--force-first-run` sets it, which is how the runtime suite and the probe ask for onboarding.

*Alternatives.* A `UserDefaults` flag in `ClairUI` needs no engine change, but it lives outside the data folder: a throwaway `--user-data-dir` would share it with the user's real Clair, an existing user would have no flag and so see onboarding after an update, and the engine, which must hold the window back, couldn't read it without a second contract call. A profile preference would be lost with the profile. Using `IsChromeFirstRun()` alone can't bring onboarding back after a quit: it's true once.

### D2. The engine holds the startup window back and tells `ClairUI`

A new hook patch, `onboarding.patch`, holds the launch in `StartupBrowserCreator::LaunchBrowser` (`chrome/browser/ui/startup/startup_browser_creator.cc`), the one function every launch that opens a normal browser window goes through: the first process's startup (`ProcessCmdLineImpl` → `LaunchBrowserForLastProfiles`, or `ProcessLastOpenedProfiles` once per last-opened profile), a second launch handed over by the process singleton (`ProcessCommandLineAlreadyRunning`) and `AppController`'s `LaunchBrowserStartup`. Its window-opening branch, `if (!IsSilentLaunchEnabled(command_line, profile))`, also asks `clair::HoldsStartupLaunch(…)` with the call's arguments. Chromium holds a launch at the same branch for its own first run flow (`FirstRunService::OpenFirstRunIfNeeded`, then `OpenNewWindowForFirstRun`, which calls `LaunchBrowser` again), and the hold copies that pattern. While onboarding is unfinished, the overlay keeps the arguments (the command line, a weak pointer to the profile, the folder, whether it's the process's startup and Chromium's first run) and answers yes. The branch is skipped and the launch ends as a silent one: the profile is loaded and no window is open. `ProfileLaunchObserver::AddLaunched` still runs after the branch.

The places where `StartupBrowserCreator` checks `--no-startup-window` (`IsSilentLaunchEnabled`, `ShouldLoadProfileWithoutWindow` and `ProcessCmdLineImpl`) are left alone. They decide that a launch opens no window at all, which is a "launch that opens no browser window" in this design's terms, and the hold comes after them. `--app`, `--app-id` and `--headless` return from `ProcessCmdLineImpl` before `LaunchBrowser`, and a hidden login item launches with `--no-startup-window`, so none of them is held.

When it first holds a launch, the overlay posts a task that calls a new entry point method, `+showOnboarding`, on `ClairUIEntryPoint`, and `ClairUI` shows the window. The profile `LaunchBrowser` was given is already loaded: `CreateInitialProfile` loads the startup profile before `StartupBrowserCreator::Start`. If the native layer isn't running, or its `ClairUI` lacks `+showOnboarding`, the overlay clears the preference and holds nothing.

The preference is set in `clair::StartNativeLayer`, which runs once the main menu is built. `first_run::IsChromeFirstRun()` is decided and cached earlier, in `PreCreateThreadsImpl`, and stays true for the whole process even after the `First Run` file is written. Chromium checks `respondsToSelector:` first, as it does for `textFor:name:`; an older `ClairUI` that lacks the method gets its window opened as before, with the preference cleared.

The hold applies only to a launch that would open a normal browser window. A launch with `--app`, `--app-id`, `--no-startup-window` or `--headless` leaves the preference as it is and shows no onboarding; the next normal launch does.

Get Started calls a new host method, `-finishOnboarding`. The overlay clears the preference and opens the first window by running each launch it held again, through a new `StartupBrowserCreator` and `LaunchBrowser` with the kept arguments, as `OpenNewWindowForFirstRun` does. It keeps "process startup", which `StartupBrowserCreatorImpl::DetermineBrowserOpenBehavior` needs in order to restore the last session synchronously, so session and startup preferences apply as on any launch. A held launch whose profile has gone is dropped. If none is left, the overlay opens a window for the last used profile.

`native/ClairHost.h` gains exactly these two: `+showOnboarding` on the entry point and `-finishOnboarding` on the host.

### D3. No browser window while unfinished, refused at creation

The same patch asks `clair::OnboardingHoldsWindows()` in `GetBrowserWindowCreationStatusForProfile` (`chrome/browser/ui/browser_window/internal/create_browser_window_non_android.cc`), which then answers `kErrorProfileUnsuitable`. No caller tells the error values apart; each one compares with `kOk`, so an existing value works and a new one would add nothing. That is one place for every way to ask: New Window, New Incognito Window, the History and Bookmarks menus, Help's links, About's links, the Dock menu, a link from another app, AppleScript and extensions. `OnboardingHoldsWindows()` is true only from the first held launch until `-finishOnboarding`. A launch that shows no onboarding (D2) refuses nothing, so an `--app` window opens while onboarding is unfinished.

A refused creation must be harmless to its caller. `Browser::Create` and `CreateBrowserWindow` `CHECK` that the status is `kOk`, so a caller that creates a browser without asking first would crash. These are the callers that ask, and what a refusal does there (Chromium 157 on macOS; ChromeOS, Windows, Linux and test files are left out):

| Caller | On a refusal |
|---|---|
| `AppController`'s `OnProfileLoaded` (`app_controller_mac.mm`), behind `RunInLastProfileSafely` and `RunInProfileSafely` | Runs its callback with no profile. With no window, every `commandDispatch:` command does nothing: New Window, New Incognito Window, Open File, Settings, About, History, Downloads, Extensions, Help, Bookmark Manager, Clear Browsing Data and Import. So do the Dock menu's `commandFromDock:`, links from other apps once startup is done (`OpenStartupTabsInBrowser`) and `-[ClairHost openURL:]`. |
| `applicationShouldTerminate:` (`app_controller_mac.mm`) | Leaves the profile out of the downloads-in-progress count. Quitting doesn't warn about the import's extension downloads and opens no window to show them. |
| `chrome::OpenEmptyWindow` (`browser_commands.cc`) | Returns null. |
| `ScopedTabbedBrowserDisplayer` | Leaves its browser null. |
| `Navigate()`'s `GetOrCreateBrowser`, and its `NEW_POPUP` and `NEW_WINDOW` cases (`browser_navigator.cc`) | Return no browser, and `NavigateImpl` returns null. |
| `OmniboxEverywhereService::OpenUrlWithInPlaceWindow` | Opens nothing. |
| `WebAppLaunchProcess::Run`, `NavigationCapturingProcess`, `LaunchWebApp` (`web_app_launch_utils.cc`) | Return null, or leave the navigation alone. |
| `OpenApplicationTab` and `OpenApplicationWindow` (`application_launch.cc`) | Return null. |
| AppleScript's `-[WindowAppleScript initWithProfile:]` | Returns nil. |
| `AuthenticatorRequestWindow`, `AuthSessionRequest` (`auth_session_request.mm`), `WebAuthFlow::DisplayAuthPageInPopupWindow` | Show no popup, and fail. |
| `ChromeWebContentsHandler`'s `OpenURLFromTab`, `AddNewContents` and `RunFileChooser` | Open nothing, or cancel. |
| `StartupBrowserCreatorImpl::OpenTabsInBrowser` | Returns null. It isn't reached while a launch is held (D2). |
| The captive portal login (`chrome_security_blocking_page_factory.cc`) | Opens no window. |
| Extensions: `OpenTabHelper`, `ChromeExtensionHostDelegate::CreateTab`, `windows.create`, `tabs.create`, `runtime.openOptionsPage` | Open nothing. The API calls fail with `kBrowserWindowNotAllowed`. |
| `DevToolsWindow::CreateDevToolsBrowser`, `AppShimManager::OpenAppURLInBrowserWindow` | Open nothing. |

These paths create a browser without asking and can be reached with no window open, so the request is stopped earlier:

| Path | Stop |
|---|---|
| Startup and second launches reach `SessionRestore` through `StartupBrowserCreatorImpl::Launch`, and `SessionRestore` creates browsers without asking (`session_restore.cc`). | The hold in `LaunchBrowser` (D2): no launch gets that far while onboarding shows. |
| A link from another app, from Handoff or at startup that a link rule routes: `openStartupTabsReplacingNTP:` → `clair::RouteLinksFromOtherApps` → `ClairWindowGroup::OpenInSpace`, whose no-window branch calls `CreateBrowserWindow`. `-[ClairHost openURL:inProfile:]` and `HandOverToLastSpace` reach the same branch. | Overlay: `OpenInSpace`'s no-window branch and `ClairWindowGroup::EnsureMember` ask for the status first, and give up as they do for a profile that can't load. |
| The Bookmarks menu: `openBookmarkMenuItem:` → `DoOpenBookmark` (`bookmark_menu_cocoa_controller.mm`), and `BookmarkRestorer`. They call `CreateBrowserWindow` when there is no tabbed browser. | Patch: `DoOpenBookmark` returns when the status isn't `kOk`. |
| The History menu's recently closed items, and Reopen Closed Tab with no window: `TabRestorer::RestoreByID` (`app_controller_mac.mm`) → `TabRestoreService::RestoreEntryById` → `BrowserLiveTabContext::Create`, which creates a browser. | Patch: `RestoreByID` returns when the status isn't `kOk`. |
| A Dock click: `applicationShouldHandleReopen:hasVisibleWindows:` finds no browser window and goes on to `AttemptSessionRestore` or `CreateBrowser`, behind `RunInLastProfileSafely`. The refusal stops it there, but the method's once-only restore is used up. | Patch: the method asks `clair::HandleReopenForOnboarding()` first (below). |

These paths are left as they are, because nothing in Clair reaches them with no window open: `ExtensionInstallUIDesktop::OnInstallSuccess` (the importer installs with `skip_post_install_ui`), a `.crx` download with no page (`download_crx_util.cc`), `BackgroundModeManager`'s status icon menu (Clair shows no status icon), `ShowSingletonTab(Profile*)`, and `BrowserCloseManager`'s downloads page, which needs a window that is closing.

`ClairUI` also disables its own commands and Chromium's window-opening menu items while onboarding shows (D8). The refusal is the safety net, not what the user meets.

A Dock click reaches `applicationShouldHandleReopen:hasVisibleWindows:`. The patch has it call `clair::HandleReopenForOnboarding()` first. While onboarding shows, that call brings the onboarding window forward through `+showOnboarding` and reports the click as handled, and the method returns `NO`.

*Alternatives.* **A hidden browser window** made at startup and shown on Get Started would let the importer write Today tabs unchanged. But Chromium shows and activates windows from many places (a tab activation, a link opening, session restore), and each would reveal it; "the window exists but must not show" can't be enforced at one point. **Letting windows open beside onboarding** needs no refusal, but then onboarding isn't the first thing a new user has to finish. **Disabling menu items only** leaves the Dock menu, AppleScript and Help's links.

### D4. Links from other apps get no handling of their own

A link another app sends while onboarding shows asks for a browser window as any other request does, and D3 refuses it: nothing opens, and nothing is kept for later. The author decided onboarding doesn't have to handle them. The only work is D3's: the refusal must be harmless on this path too.

The path starts at `-[AppController application:openURLs:]` → `openStartupTabsReplacingNTP:`. Until `applicationDidFinishLaunching:` has run, that method queues the links, then opens them through itself at the end of `applicationDidFinishLaunching:`. A link that a link rule matches goes to `clair::RouteLinksFromOtherApps` → `ClairWindowGroup::OpenInSpace`, whose no-window branch D3 stops. The rest go to `OpenStartupTabsInBrowser` → `RunInLastProfileSafely` → `OnProfileLoaded`, where D3's refusal leaves no profile, so `OpenStartupTabsInBrowserWithProfile` isn't called. Handoff (`application:continueUserActivity:`) takes the same path.

### D5. Today tabs wait in Local State

`ClairImport::WriteToday` with no window group and onboarding unfinished stores the plan's Today tabs, per profile and Space, in a Local State list beside D1's preference, and counts them in the summary as imported. Before storing, each item passes the checks `WriteTodayIn` makes now: a tab's URL, and both of a split's, must be openable (`IsOpenableURL`), and a split has two panes. One that fails isn't stored or counted. It goes into the import's result as skipped with the reason it gets today (`invalidURL`), which the summary screen doesn't show (`browser-import`, "Importing and its summary"). The summary counts what passes the checks; when a counted tab shows is the replay's matter, below. Splits keep their panes and ratio. When the first window group opens, the overlay writes them, profile by profile, through the code that writes Today tabs now (`EnsureMember`, then `WriteTodayIn`). An entry leaves the list once it's handled: written, or skipped because its Space already shows that URL or that split, as `WriteTodayIn` skips it now. So an entry is consumed the first time its profile's member exists, and a tab the user closes later can't come back from the list. The write runs after the member's own tabs are in place, a restored session's included, so the check for an existing URL sees them. If a profile's member can't be made, as when the profile fails to load, that profile's entries, and only those, stay in the list, and the overlay tries again the next time a window group gets a member for that profile, in this launch or a later one. That is the only trigger that consumes a remaining entry. A tab is dropped unwritten only when its profile or Space no longer exists.

The summary keeps one count of Today tabs: a kept tab counts as imported. A separate "waiting" count would describe the engine's state at a moment when the user can't see any tab yet, and with the retry above a counted tab does appear unless the user deletes its profile or Space first.

Storing skips a tab or split the list already holds for the same Space, so importing twice before a window opens keeps one copy; the duplicate counts as already in Clair, as "Importing again" does for tabs in a window.

Outside onboarding nothing changes: an import with no window open still can't happen, since the menu item opens a window first.

*Alternative.* Keeping them in memory is simpler but loses them when the user quits before Get Started, after a summary that counted them.

### D6. One description of the import's steps, two presenters

`ImportDialog.page(for:)` splits in two. A new value, `ImportStepContent`, describes the flow's current step with nothing of a dialog in it: title, message, content view, the default button's title, state and action, the Back action if any, and whether the step has buttons. `ImportDialog` builds its `ClairDialogPage` from it, adding Cancel and Done. Onboarding builds its screen from the same value, adding Skip and Continue. It adds no Back of its own: the value's Back, between the import's steps, is the only one onboarding shows. The step views move out of `private` into the `Import` folder, unchanged.

Onboarding's import content area is `ImportDialog.contentWidth` wide, so the step views lay out exactly as in the card.

Onboarding only goes forward, so one `ImportFlow` is made when Next shows the import screen. Skip on a step abandons the flow. Skip isn't offered while an import runs: that step has no buttons, as in the dialog.

*Alternative.* Presenting the existing `ClairDialog` card inside the onboarding window would reuse more, but a card on a dimmed window inside a window that is itself a card-sized panel draws two frames, and its Cancel and Done can't become Skip and Continue without the same split.

### D7. The onboarding window

`OnboardingWindowController` owns an `NSWindow` holding an `NSHostingController`, as `AboutWindowController` does: style mask `.titled` and `.fullSizeContentView` only (so no close, minimise or zoom button), a transparent title bar, not resizable, centred, movable by its background, 640 × 520 pt. It is not a browser window, so `BrowserWindowController.main` and the window list ignore it.

`OnboardingModel` (`@Observable`) holds the screen: `.welcome`, `.importing(ImportFlow)` or `.locationBar`. `OnboardingView` draws it. The button row is `ClairDialog`'s row view, so Skip, Back and the default button look and sit as a stepped dialog's (`dialogs`, "Stepped dialogs"), with Esc and Return shown beside their buttons. The welcome screen's Next is the exception: it stands alone in the middle of its row, under the icon and the word. Screens crossfade; with Reduce Motion they switch.

The location bar screen shows `LocationBarPicker` bound to `ToolbarPreference`, about twice Settings' size. The first browser window reads the preference when Get Started makes it.

Each control has an accessibility identifier (`clair.onboarding`, `clair.onboarding.next`, `clair.onboarding.skip`, `clair.onboarding.getStarted`), which the runtime suite finds.

### D8. What `ClairUI` turns off while onboarding shows

`NativeLayer` holds the onboarding controller. While it shows:
- `ImportMenu` and `SettingsWindowController` disable their items, and Clair's own menus that open windows or pages (`SpacesMenu`, `TabsMenu`, `HelpMenu`, `PinsMenu`, `SplitMenu`) validate as with no window open.
- Chromium's items that open a window are disabled by their command tags, never by their titles (New Window, New Incognito Window, New Tab, Open Location, Reopen Closed Tab, and the History and Bookmarks menus' items).
- `UpdateController` treats onboarding as a reason a silent relaunch isn't safe, beside the host's `silentRelaunchBlockers`. It's `ClairUI`'s own check, so `ClairRelaunchBlockers` doesn't change.

### D9. The welcome word

One catalog key, "Welcome", with a comment telling translators it's a greeting that stands alone on Clair's first screen. `WelcomeWords` builds the round once: for each language in `Bundle.localizations` of `ClairUI`'s bundle it looks the key up in that language's folder with a sentinel as the default value, and leaves out a language that returns the sentinel. The round starts with the language `ClairUI` shows (`Bundle.preferredLocalizations.first`, the choice `localization` already makes) and goes on in the catalog's order. English is always in it.

`WelcomeWordView` shows one word for 2 seconds, then crossfades over 0.4 seconds to the next, with each word's `Text` given its language through `.environment(\.locale)` and `typesettingLanguage`, so Japanese, Korean and the two Chinese scripts take their own letterforms. Its accessibility label is the first word, and the view is one static-text element that posts no change. With Reduce Motion (`accessibilityReduceMotion`) the round has only its first word.

**Translations.** The implementer writes the 12 languages' translations of "Welcome" and of onboarding's other strings, and uploads them to Crowdin by the procedure in `docs/native-window.md`, "Translations made outside Crowdin": in a clean worktree of `main`, once the merge has put the English strings in the catalog and the sync has sent them to Crowdin, with `crowdin upload translations -l <Crowdin id> --import-eq-suggestions` for each language, then discarding the catalog's local changes. They come back in the `l10n_crowdin` pull request. Nothing is committed to the catalog by hand.

The other screens' text is looked up the usual way. `scripts/check-localization.sh` must accept the per-language lookup; if it flags it, the lookup goes behind a helper the check knows, with a test.

*Alternative.* A list of greetings written into the source would show every language from day one, but it puts translations outside Crowdin, which the catalog rules forbid, and a language could ship with a word no translator of that language chose.

### D10. Testing

- **Unit tests (`ClairUITests`, in CI):** `OnboardingModel`'s transitions with a fake host and import environment, including Skip on each step, the import's own Back, no way from a screen to an earlier one, a failed import and Get Started calling `finishOnboarding` once; `WelcomeWords` against a fixture bundle (order from each starting language, a language without the word, no translations at all); `ImportStepContent` giving the dialog the page it gave before, checked against the existing `ImportDialog` tests; the menu items' validation while onboarding shows; `UpdateController` refusing a silent relaunch.
- **Runtime tests (`OnboardingTests`, a new class with `--force-first-run`):** onboarding shows and no browser window does; Cmd+N and a Dock reopen open nothing; quitting on each screen and relaunching (without `--force-first-run`, same data folder) shows onboarding again; Get Started with Sidebar chosen opens a window without a toolbar and a relaunch shows no onboarding; an import from a Chrome fixture, as `ImportTests` uses, brings Today tabs into the first window. A new class lands in group 3 of `.github/scripts/quality/runtime-test-group.sh` unless listed; its duration decides where it stays.
- **`AppTests.testLaunchWithoutTheFirstRunPage`** now meets onboarding: it finishes onboarding through its buttons, then checks for the first run page as before.
- **By hand:** `tests/probe/launch-clair.sh` gains `--first-run`, which passes `--force-first-run` in place of `--no-first-run`. Checked in Light and Dark Mode, with Reduce Motion, with VoiceOver, and on a French system.

## Risks / Trade-offs

- [A caller of browser window creation assumes success and crashes on a refusal] → D3's read of every caller before the patch is written, the menu items disabled in D8, and a runtime test that tries each command while onboarding shows.
- [The startup hold breaks a launch path Chromium has and Clair doesn't test, such as a launch as a login item] → the hold applies only where Chromium would open a normal window (D2), and `finishOnboarding` runs Chromium's own startup launch instead of a new code path.
- [The cycle shows only "Welcome" until the translations are in the catalog] → the implementer translates onboarding's strings and uploads them to Crowdin once its English is there (D9, tasks.md group 7), so the translation pull request that follows the merge brings all 12 languages. A release cut between the two would ship the English word alone, so no release is cut until that pull request has merged.
- [A crash between the `First Run` file being written and the preference being set leaves a new user without onboarding] → the overlay sets the preference at the same point of startup where the first run is determined, before any window work. What remains is a crash inside that step, which is accepted.
- [The engine key changes, so every push restarts the 20-minute patch check until the engine is published] → the engine work lands first and is built before the `ClairUI` work is pushed (tasks.md).
- [Held Today tabs for a profile the user deletes before the first window opens] → the overlay drops a held tab whose profile or Space no longer exists when it writes them.
- [Clair crashes after a kept tab is written to its window and removed from the list, before Chromium's session service has saved the tab] → accepted: the tab is lost, as any tab opened just before a crash is, and as a Today tab from an import with a window open is in the same moment. Chromium's session service saves on its own schedule and reports no point at which a tab is durable, so the list can't wait for one; keeping the entry until a later launch instead would bring back a tab the user closed meanwhile.
- [A profile fails to load when the first window opens, after the summary counted its Today tabs] → they stay in the list and are written when a window next opens for that profile (D5).

## Migration Plan

Nothing migrates: existing data folders keep the preference false. Rolling back to an engine without the patch leaves an unread preference in Local State, which Chromium ignores.

## Open Questions

- The window's exact size and the picker's scale are set by eye against the import step with the most content (Safari's instructions) once it draws.
- Whether `OnboardingTests` stays in group 3 depends on its measured duration.
