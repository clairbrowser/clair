# Proposal

## Why

Today tabs pile up: Clair restores every one at each launch (`browser-window`, "Tabs always restored at launch") and closes none until the user does. Arc keeps its sidebar clean by archiving tabs left unviewed for a while; change 1's proposal ruled out an archive, but not closing them. A setting that closes unpinned tabs the user hasn't looked at for a chosen time gives Clair Arc's tidy sidebar, while pinned tabs and favorites stay as they are.

## What Changes

- **New setting:** the General page gains a card of its own, below the current one, with the row "Automatically close unpinned tabs" and a pop-up menu: Off, 12 hours, 24 hours, 3 days and 7 days. 3 days is the default. The choice is one for the whole app, kept across launches.
- **Closing idle Today tabs:** while the setting isn't Off, Clair closes every Today tab, in every Space and profile, that no one has looked at for that long. The time counts from when the tab, or its Peek, last showed in a window, or from when it opened if it never showed, and it keeps counting while Clair is quit.
  - Pinned tabs, favorites and tabs in folders never close this way, whether or not their pages are open.
  - A Today split closes as one row, once both its pages are idle long enough.
  - A tab that shows in a window, plays sound, or uses the camera, microphone or screen capture is kept until it stops.
  - Incognito and guest tabs are left alone; they end with their windows anyway.
  - Closing doesn't ask: no leave-page confirmation shows, as Arc archives without asking. The closed tabs are in history, and Restore Last Closed Tab brings them back.
- **When it happens:** at launch once the session is restored, every few minutes while Clair runs, and soon after the setting changes. A change applies without relaunching.
- `browser-window`'s "Tabs always restored at launch" now says restored tabs stay until the user closes them or they're closed automatically.

## Capabilities

### New Capabilities

- `tab-auto-close`: closing Today tabs that have gone unviewed for the chosen time: which tabs count, how idle time is measured, which tabs are kept, and when the check runs.

### Modified Capabilities

- `settings-window`: the General page's new card with the "Automatically close unpinned tabs" pop-up menu and its default.
- `browser-window`: "Tabs always restored at launch" allows for tabs closed automatically.

## Impact

- `native/ClairUI/SettingsWindow.swift`: a second card on `GeneralSettingsView`, and a new `TabAutoClosePreference` stored in `UserDefaults`.
- `engine/overlay/chrome/browser/clair/`: a new `clair_tab_auto_close.{h,mm}` that reads the preference, finds the idle Today tabs through `ClairSpaceTabs` and closes them, started from `clair_native_layer.mm`. It's added to the build in `engine/patches/clair/native-window-hook.patch`'s source list. Each tab's last in-use time rides in the session beside Clair's other per-tab values (`clair_space_session.{h,mm}`, `space-session.patch`).
- `engine/patches/clair/close-skipping-unload.patch` (new): a `TabCloseTypes` flag that closes a tab without running its unload handlers, and `ClairBrowserWindow::CloseTabAutomatically` using it. The engine key changes, so this needs an engine build.
- `native/ClairHost.h`: no change; the engine reads the preference from `UserDefaults`, as it does for restoring windows.
- `tests/runtime/ClairRuntimeTests/`: a new `TabAutoCloseTests` class with a test-only time scale, added to one of `quality.yml`'s groups, and a Settings check.
- `docs/native-window.md`: the auto-close section.
- A Changie fragment (user-facing).
