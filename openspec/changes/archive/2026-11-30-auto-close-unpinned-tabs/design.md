# Design

"`add-spaces` D*n*", "`add-pinned-tabs-and-favorites` D*n*" and "`add-profiles` D*n*" below are decisions in those changes' archived `design.md`.

## Context

See proposal.md for why, and `specs/tab-auto-close/spec.md`, `specs/settings-window/spec.md` and `specs/browser-window/spec.md` for the behavior.

**Clair today:**
- **Tabs.** `ClairSpaceTabs` (`engine/overlay/chrome/browser/clair/clair_space_tabs.{h,mm}`), one per profile, keeps each Space's Today list and the tabs bound to pins and favorites. `ClairSpaceTabs::All()`, `is_regular()`, `TabsIn(space)`, `PinOf(tab)` and `IsFavoriteTab(tab)` tell a Today tab from a bound one. `ClearToday` closes a Space's Today tabs through `ClairBrowserWindow::CloseTab`, skipping Peeks, which close with their parent.
- **Last viewed.** `clair_browser_window.mm` has `LastActive(row)`: the later of the row's and its Peek's `TabInterface::GetLastActiveTime()`. Chromium sets `WebContentsImpl::last_active_time_` to now when the contents is created and each time it becomes visible, not when it's hidden. Session restore keeps it: `SessionServiceBase` writes `CreateLastActiveTimeCommand` on activation and in the rebuild, and `session_restore.cc` passes `tab.last_active_time` to the restored contents.
- **Per-tab session data.** `clair_space_session.{h,mm}` and `space-session.patch` carry Clair's per-tab values (`clair_space`, `clair_order`, `clair_window`, the pin and name) in the session's tab extra data, written through `SessionService::AddTabExtraData` and read back in `CreateRestoredTab` (`add-spaces` D6).
- **Media state.** `IndicatorsOf` in `clair_space_tabs.mm` reads camera, microphone and screen capture from `MediaStreamCaptureIndicator`; `WebContents::IsCurrentlyAudible()` gives sound.
- **Preferences.** Settings rows that the engine needs are `UserDefaults` keys it reads with `NSUserDefaults` (`ClairRestoreWindows` in `clair_window_group.mm`, the Peek keys each time a link opens). `GeneralSettingsView` in `native/ClairUI/SettingsWindow.swift` is one grouped `Form` card.

## Goals / Non-Goals

**Goals:**
- An idle time that matches what the user sees: from when a tab stopped being shown or used, not from when it was first shown, and the same after a relaunch.
- No dialogs and no change to what any window shows when tabs close.
- A runtime test that runs in seconds, not hours.

**Non-Goals:**
- An archive, or a list of tabs closed automatically. History and Restore Last Closed Tab are the record, as change 1 decided.
- A per-Space or per-profile time, as Arc's is per profile. One app-wide value, as asked.
- Unloading pinned tabs' or favorites' pages to save memory. That's Chromium's Memory Saver.

## Decisions

### D1. The engine closes the tabs; ClairUI only stores the choice

A new `ClairTabAutoClose` (`engine/overlay/chrome/browser/clair/clair_tab_auto_close.{h,mm}`), created once in the native layer's start-up after profiles load, owns a `base::RepeatingTimer` and the sweep. `ClairUI` writes the choice to `UserDefaults` and the engine reads it on every sweep, as it does for the Peek keys, so `ClairHost.h` doesn't change.

*Alternative:* a timer in `ClairUI` calling a new host method. Rejected: the tab list, last-active times and media state are all in the engine, and the contract would grow for no gain.

### D2. The stored value

`UserDefaults` key `ClairCloseUnpinnedTabsAfterHours`, an integer: `0` (Off), `12`, `24`, `72` or `168`. `TabAutoClosePreference` in `ClairUI` registers `72` as the default and maps the menu's choices; the engine treats a missing key or any other value as `72`, so both sides agree on the default without the engine depending on `ClairUI`'s registration.

*Alternative:* store a duration in seconds. Rejected: it invites values the menu can't show.

### D3. Idle time

A tab's idle start is the latest of:
1. `LastActive(row)`, moved from `clair_browser_window.mm`'s anonymous namespace to `ClairBrowserWindow::LastActiveTime(row)`, so both use it;
2. its *last in use* time, which Clair keeps itself, defined below.

A tab is *in use* while any `ClairBrowserWindow` shows it as its active row or as a pane of its split, whether minimized or not, or holds a still of it, or while it or its Peek is audible or capturing camera, microphone, tab, window or display (the same checks as `IndicatorsOf`, factored into `clair::IsPlayingOrCapturing`). Each sweep sets the last in use time of every tab in use to now. `ClairSpaceTabs`' per-tab `WebContentsObserver` sets it too when a page becomes hidden (`OnVisibilityChanged`) or falls silent (`OnAudioStateChanged`), so hiding a tab or stopping its sound counts from that moment rather than from the next sweep. A capture stopping counts from the last sweep that saw it, which is at most five minutes early.

This is needed because Chromium's last active time is set when a tab is shown, not hidden: a tab shown for 13 hours and then hidden would otherwise close at the next sweep under a 12-hour setting.

The last in use time rides in the session as tab extra data under `clair_last_used` (`base::Time` microseconds since the Windows epoch, as a decimal string), written through `SessionService::AddTabExtraData` when it changes. `ClairSpaceTabs::SessionTags` and `clair::ReadSpaceExtraData` carry it with the other keys, so `space-session.patch`'s existing hooks write it in the rebuild and for Reopen Closed Tab, and read it back in `CreateRestoredTab`, without a change to the patch. A restored tab without it uses `LastActive` alone. Time while Clair is quit counts, since both are wall-clock times.

*Alternative:* only `GetLastActiveTime()`. Rejected for the reason above. *Alternative:* a separate store file. Rejected: the session already carries each tab's Clair values and is restored with the tab.

### D4. The sweep

`Sweep()` always updates the last in use times (D3), so a tab used while the setting is Off counts from when that use stopped once the user turns it on. When the preference is `0`, it stops there and closes nothing. Otherwise, for every regular `ClairSpaceTabs` (D1 of `add-profiles`: incognito and guest lists aren't regular), for every Space and every tab `TabsIn(space)` lists that isn't a Peek and has no `PinOf`:
- a tab in a Today split is looked at with its split partner: both must be idle, and both close;
- a tab in use, or whose split partner is, is kept;
- otherwise, if now minus its idle start is at least the chosen time, its handle is collected.

Then each collected handle that is still alive closes through `ClairBrowserWindow::CloseTabAutomatically` (D5). Folder tabs and favorites are bound tabs with a pin, so the `PinOf` check leaves them out, as it leaves out pinned tabs and pinned splits. Collecting handles first, as `ClearToday` does, keeps the lists stable while tabs close.

The timer runs every five minutes. The sweep also runs once session restore has finished, through `SessionRestore::RegisterOnSessionRestoredCallback`, as `ClairSpaceTabs` and `ClairWindowGroup` already use, posted as a task so Clair's own restore callbacks have placed every tab in its Space first, so tabs idle past the time while Clair was quit close at launch. A change to the preference is seen by the next timer tick, which meets "within five minutes" without observing `UserDefaults`.

*Alternative:* a timer per tab firing at its own deadline. Rejected: more state to keep right through moves, splits and restores, and the spec's granularity is minutes.

### D5. Closing without asking

A leave-page dialog that appears on its own, hours after the user left a tab, would be worse than Arc's silent archive, so auto-close skips unload handlers. `TabStripModel::CloseTabs` (`chrome/browser/ui/tabs/tab_strip_model.cc`) has no way to: it runs `ShouldRunUnloadListenerBeforeClosing` and `RunUnloadListenerBeforeClosing` for every tab. A new patch, `engine/patches/clair/close-skipping-unload.patch`, adds `TabCloseTypes::CLOSE_SKIP_UNLOAD_LISTENERS` to `tab_enums.h` and has `CloseTabs` treat a tab closed with it as one without listeners at its four call sites, so it takes the fast-shutdown and detach path at once. `ClairBrowserWindow` gains `CloseTabAutomatically(tab)`, which goes through `CloseTab`'s holder and split handling and ends in `CloseWebContentsAt` with `CLOSE_CREATE_HISTORICAL_TAB | CLOSE_SKIP_UNLOAD_LISTENERS`, without `CLOSE_USER_GESTURE`. Restore Last Closed Tab and history then work as for any close. A tab that isn't shown can't be the active tab of any window (D3 keeps shown tabs), so no window's selection or Space changes.

*Alternative:* keep tabs whose page has a `beforeunload` handler. Rejected: Gmail, Docs and many other sites always register one, so those tabs would never close, and Restore Last Closed Tab brings a tab back.

### D6. The Settings row

`GeneralSettingsView` gets a second `Section` holding `Picker("Automatically close unpinned tabs", selection:)` with `.pickerStyle(.menu)`, bound with `@AppStorage(TabAutoClosePreference.key)` and showing `72` for any value it doesn't list. A grouped form puts the second section in its own card with the spacing the Advanced page's cards have. The picker gets `accessibilityIdentifier("clair.autoCloseTabsPicker")`, and its label is its VoiceOver name.

### D7. Testing time

A launch environment variable, `CLAIR_TEST_AUTO_CLOSE_HOUR_SECONDS`, read once by the engine as `IdleInstallSchedule` reads `CLAIR_TEST_UPDATE_IDLE_SECONDS`, makes one "hour" of the setting that many seconds and the sweep run every second. It is honoured only when the value is a positive integer, and ignored otherwise. `TabAutoCloseTests` launches with it set to `1`, so "12 hours" is 12 seconds.

## Risks / Trade-offs

- [A tab's capture stops between sweeps] → its idle time starts up to five minutes early. At the shortest setting, 12 hours, that's under 1%.
- [Tabs close while the user is away and they didn't expect it] → the default is 3 days, not Arc's 12 hours; Restore Last Closed Tab and history bring tabs back, and Off is one choice away.
- [Many tabs closing at once at launch flood Restore Last Closed Tab's stack] → accepted: it's the same as Clear Today closing a Space's tabs.
- [Chromium's `last_active_time` isn't written for a tab Clair activates outside `TabStripModel`] → D3's own `clair_last_used`, written on deactivation and each sweep, covers it; `TabAutoCloseTests` checks the relaunch case.
- [A form a user left half-filled is lost] → accepted, as in Arc; history and Restore Last Closed Tab reopen the page, and Chromium restores form state where it can.

## Migration Plan

None: the setting is new, and Clair hasn't been released. A user who never opens Settings gets 3 days from the first launch with this change, so their Today tabs idle for longer than that close at that launch.
