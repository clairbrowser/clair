# Proposal

## Why

Whenever a window has nothing to show, Clair opens a real new tab page and lists it in the Space: for every File › New Window, an empty Space, a Space's last tab closing, a still whose tab closed in another window, and a launch with nothing to restore. A window that finds every tab of a Space showing elsewhere opens one too. Those "New Tab" rows are tabs nobody asked for. They stay in the Space after their window closes or moves on, show in every other window on that Space, and each flow has its own code to tidy them up afterwards. Arc has no such tab: a window with nothing to show is simply empty, and a tab exists only once it has somewhere to go.

## What Changes

- **A window can show no tab.** A window with nothing to show is empty: the page area shows the logo and shortcuts a new tab page shows, no row is highlighted, and the URL field reads "Search or Enter URL…". Entering something in the command bar opens a tab at the top of the Space, as Cmd+T does. Nothing is added to the Space until then, and nothing is left behind when the window closes or shows a tab. The command bar opens by itself when a window opens empty, when a close leaves it empty, and on a switch to a Space that lists no tab.
- **BREAKING: these flows no longer create a tab.** Each leaves the window with no tab where it opened a listed new tab page:
  - File › New Window while another window is open;
  - switching to a Space that lists no tab to show, and a Space just created;
  - closing the last tab a window could show, by the user, by its page, by an extension, or with Clear;
  - a still whose tab is closed in another window, or reopens in another profile;
  - a launch, a restored window or a reopened last window with no tab to show in its Space;
  - a new window opened on a Space without a page to load;
  - a new incognito or guest window, and closing such a window's last tab, which closes the window today.
- **BREAKING: a Space switch shows the window's own tab, or none.** Switching to a Space shows the tab this window last showed there, taken from a window that shows it now, which keeps a still. A window that never showed a tab there stays empty, with the command bar closed unless the Space lists no tab at all; only a window Clair opened at launch, or by reopening the last window, falls back to the Space's most recently active tab, so the first switch after a launch still lands on a tab. Today a switch looks for a tab no window shows, and opens a new tab page with the command bar when there is none.
- **BREAKING: a split's new pane goes with its command bar.** Add Split View still opens a pane with the command bar on it, but closing the command bar without choosing a page closes the pane, as in Arc, where it leaves a new tab page in the split today. The page chosen replaces the pane's new tab page in its history, so Back can't return to it.
- **BREAKING: incognito and guest windows show Clair's logo and shortcuts,** not Chromium's page that explains the mode.
- **Commands in a window with no tab.** Cmd+L and a click on the URL field open the command bar as Cmd+T does. Close Tab closes the window. Commands that act on a tab or its page do nothing.
- **BREAKING for `docs/product.md`:** "A window always shows a tab" is listed there as a deliberate difference from Arc. This change ends that difference.
- **Unchanged:** Cmd+T and the "New Tab" row, and a tab the user or an extension opens on the new tab page itself.
- **Left for a later change:** restoring two windows that showed the same tab, one live and one on its still. A window on a still or with no tab holds no tab of its own, so the session saves nothing for it; it doesn't come back today, and won't after this change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spaces`: a window may show no tab; what a window shows for a new window, a Space switch, a new Space, a close and a lost still; when the command bar opens by itself.
- `browser-window`: what a launch, a restored window and a reopened last window show when their Space has no tab to show.
- `command-bar`: the command bar of a window with no tab opens a new tab; Cmd+L and the URL field there.
- `new-tab-page`: a window with no tab shows the same logo and shortcuts, in incognito and guest windows too.
- `sidebar`: the URL field, its buttons and the navigation buttons in a window with no tab.
- `profiles`: a new Space on another profile, and a still whose tab reopens in another profile, leave the window with no tab.
- `pinned-tabs`: Clear closing the only Today tab, or an incognito window's only tab, leaves the window with no tab; Clear from a window that shows none of its Space's tabs closes every Today tab the Space lists.
- `search-engine`: Clair's own logo and shortcuts show in every window, with or without a tab, whatever the search engine.
- `split-view`: a new pane closes with its command bar; the commands that split the shown tab are disabled in a window with no tab.

## Impact

- **Engine (`engine/overlay/chrome/browser/clair/`):** `window/clair_browser_window.*`, `window/clair_window_group.mm`, `window/clair_window_hooks.mm`, `window/clair_native_window.mm`, `window/clair_autocomplete.mm`, `window/clair_space_session.mm`, `clair_space_tabs.*`. The placeholder a still uses today becomes the one hidden page for both states. `OpenNewTabPage` and the clean-up written around it (`IsEmptiedSpacePage`, `KeepEmptiedSpace`, `CloseLaunchPage`, the launch page tracking, `ListPlaceholder`) go or shrink.
- **Engine key:** no new Chromium patch is planned, but the overlay and `ClairHost.h` are engine inputs, so the pull request needs an engine build.
- **`native/ClairHost.h`:** `activeTabID` is `ClairTabIDNone` while the window shows no tab or a still, and `ClairUI` gains a way to open a page in place of the current history entry, for a split's new pane.
- **`ClairUI`:** `BrowserWindowController`, `BrowserWindowModel`, `URLDisplay`, the new tab page view's visibility, menu validation for the tab commands.
- **Tests:** runtime tests for each flow above; unit tests for the model and the page's visibility. Existing runtime tests that expect a listed new tab page change with their scenarios.
- **Docs:** `docs/product.md` loses "A window always shows a tab"; `docs/native-window.md` gains the hidden page under "Every page is a tab in a real `Browser`" and under "What extensions see, and the user doesn't".
- **Extensions:** an extension sees the hidden page as a "New Tab", as it sees a still's today and every window on a new tab page (design, Non-Goals). One that closes it gets a blank window, not a closed one (design, Decision 2).
