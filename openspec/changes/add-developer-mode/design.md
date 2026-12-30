# Design

## Context

See proposal.md for why. [`docs/reference/arc-toolbar.md`](../../../docs/reference/arc-toolbar.md#developer-mode) has how Arc's works, with a picture.

What there is to build on:

- `PageHeaderView` is the one view for the toolbar, a split's pane headers and a Peek's toolbar. `PageHeaderState` says what it shows, `PageHeaderContent` which groups it has, and `PageHeaderPolicy` where the browser controls are.
- `TopRowView` draws the sidebar's top row as `.full`, `.compact` or `.stripped`, the last with the toolbar on.
- `ProtectedMediaModel` and `ProtectedMediaPreference` keep a setting by site for the whole app, in user defaults, and the Site Control Center has a switch for it.
- `-[ClairHost siteForURL:]` gives the site a setting goes under: the host itself for `localhost` and IP addresses.
- The runtime suite loads its pages from `127.0.0.1`.

## Goals / Non-Goals

**Goals:**

- One rule for whether a tab is in developer mode, and one for where the navigation buttons are, which every view reads.
- No Chromium patch.

**Non-Goals:**

- Room in the bar for the capture buttons before Clair has captures.
- Following Arc's bar colour, which comes from its Space themes. Clair has none.

## Decisions

### D1. Sites are kept in user defaults, as two lists

`DeveloperModePreference` keeps `ClairDeveloperModeSites`, the sites turned on, and `ClairDeveloperModeOffSites`, the local ones turned off. `DeveloperModeModel`, one for the app like `ProtectedMediaModel`, holds both and answers `isOn(for: URL?)`. A site is on when it's in the first list, or when the URL is local and its site isn't in the second. Turning a site back to its default removes it from its list, so neither grows with what changed nothing.

One list of exceptions would do for today's defaults, but a site's entry would change meaning if its default ever did.

The setting is only about `ClairUI`, so it isn't in Chromium's Local State or its content settings, which would need engine code for nothing.

*By site rather than by host:* Arc keeps hosts, so `staging.example.com` is apart from `example.com`. The author chose the site, as the switch sits beside two others that go by site.

### D2. Chromium says what's local

`ClairHost` gains `-isLocalURL:`, which returns `net::IsLocalhost`. `ClairUI` could test the host itself, but the project's rule is not to duplicate Chromium's logic, and the change needs an engine build anyway (D5, D6). It takes a URL rather than being a property of `ClairTab`, since a pinned tab that isn't open has only its URL.

This takes in `[::1]` and all of `127.0.0.0/8`, where Arc has `127.0.0.1` alone.

### D3. The developer bar is a mode of `PageHeaderView`

`PageHeaderContent` gains `.developer(navigation:toggle:close:)`. The view keeps its groups, their priorities and how they leave controls out, its dragging, its anchors and its accessibility order. New are the three buttons, the site info button, the two lines and the striped background.

A view of its own would copy the narrowing, which took the most work to get right, and the card would swap views as a tab goes between sites.

What differs from the toolbar:

- **Height:** 40 pt. The page's top is already pinned to the header's bottom, so the page, find, notices and the page-top strip follow.
- **Address:** `URLDisplay.address(for:full: true)` always, leading, in `NSFont.monospacedSystemFont` at 11 pt (6.5 pt a character in Arc), in one colour.
- **Site info:** always "i", by the author's choice, where Arc shows a lock on sites that aren't local. The toolbar's not-secure icon is left out too.
- **Background:** drawn by the header, 21 pt bands every 45 pt at 45°, about 2 levels of 255 apart in Light Mode. It follows the window's appearance, not `ToolbarBackground`. The page's colour is still read, so that a tab leaving developer mode has it at once.

### D4. One policy for where the navigation is

`PageHeaderPolicy` takes whether the shown page is in developer mode and whether the sidebar is hidden, beside the toolbar preference and the pane count:

| Outside a split, over a developer mode page | Top row, docked | Top row, revealed | Bar leads with |
|---|---|---|---|
| Toolbar on, sidebar shown | toggle, back, forward, reload | – | site info |
| Toolbar on, sidebar hidden | – | window controls only | toggle, back, forward, reload, site info |
| Toolbar off, sidebar shown | toggle, back, forward, reload | – | site info |
| Toolbar off, sidebar hidden | – | toggle, back, forward, reload | toggle, back, forward, reload, site info |

"–" is a state that doesn't exist. In a split, the sidebar follows today's rules and the developer pane's bar leads with back, forward and reload.

- **Shown sidebar:** as in Arc, whatever its toolbar setting.
- **Hidden sidebar:** nobody recorded Arc's developer bar this way. Arc's normal toolbar takes the toggle and the navigation then, so Clair's bar does too, and they stay on the screen.
- **Revealed sidebar:** its top row is what it is over a regular page, so it doesn't change as the user clicks through tabs in it.
- **Split:** Arc moves the navigation to the sidebar while the developer pane is focused. In Clair the row would change on every move between panes, so the pane keeps it.

`sidebarShowsControls` now means two things that part here: the top row's buttons, and the URL field with the pinned extensions. It becomes two properties. `TopRowView.kind(width:)` reads the first, and `SidebarTopView`, the Protected Media balloon and `bubblesInSidebar` the second.

With the toolbar on, the top row keeps the stripped row's height (27.5 pt) under the buttons' 32 pt, so nothing below moves between tabs. The buttons are centred on the window controls and reach 4.5 pt past the row, into the gap above the favorites.

### D5. DevTools through one bridge method

`ClairBrowser` gains `-toggleDevToolsPanel:`, with an enum of Console, Network and Inspect. Console and Inspect run `IDC_DEV_TOOLS_CONSOLE` and `IDC_DEV_TOOLS_INSPECT`. Chromium has no command for Network:

- with no DevTools for the tab (`DevToolsWindow::FindDevToolsWindow`), it calls the public `DevToolsWindow::OpenDevToolsWindow` with `DevToolsOptions("network")`, which opens on that panel;
- otherwise it calls `ToggleDevToolsWindow` with `Show()`, which closes a docked DevTools and brings an undocked one forward, as Console's command does.

So no patch. The cost is that Network, with DevTools undocked on another panel, brings it forward without changing the panel, as Console does today. Switching it would need a patch to reach the front end's `showPanel`.

`ClairUI` could send Console and Inspect as menu commands (`commandDispatch:`), as `ImportDialog` does for a new window, but one method for the three keeps them alike. A button in a pane that isn't focused focuses it first, through `onPane`, since the commands act on the active tab.

### D6. Page info has its own anchor

`ClairAnchorKind` gains `ClairAnchorKindSiteInfo`, which `AnchorResolver` answers with the bar's site info button, and with the site-controls button where there's no bar. Reusing `ClairAnchorKindSiteControls` would hang page info at the other end of the bar from the button clicked. Permission prompts stay on the site-controls button.

### D7. Ctrl+D is the menu item's key equivalent

The item is added to Chromium's Developer submenu, found by its tag (`IDC_DEVELOPER_MENU`), as `MainMenuTitles` does for View's. Its shortcut is an ordinary key equivalent, with no handling of its own: it isn't among those `ComesBeforePage` names, and nothing is done for text fields. So a page that has the keyboard gets the key first, as Chromium does for any menu shortcut, and in Clair's own text fields Ctrl+D is the menu's rather than macOS's forward delete.

### D8. Rows

The row's cell gets the second line and the outline from the model: `DeveloperModeModel.isOn(for:)` with the tab's URL, or the pin's when it isn't open. The line is the one "Back to Pinned URL" uses, so the two can't show together. The outline is a view beside `SharedRowRingView`, a `CAShapeLayer` with a 6 pt dash over a solid yellow line, using its yellow. It shows only on the row drawn as the open tab (`showsActive`).

### D9. The runtime suite starts with developer mode off for its server

The harness writes `ClairDeveloperModeOffSites` with `127.0.0.1` and `localhost` before each launch, as it does the toolbar preference, and the developer mode test clears it. Otherwise nearly every test would run under the developer bar, and those that check the toolbar would fail. `tests/probe/launch-clair.sh` leaves the default alone, so a comparison there of a local page now shows the bar.

### D10. The URL is edited on a session of the command bar's kind

A click on the URL makes a `CommandBarModel`, as the command bar's, for `DeveloperAddressField` over the URL and `DeveloperSuggestionsView` under the bar. Its session has a mode of its own, `ClairCommandBarModeAddressBar`, in which the engine leaves out what Clair adds to Chromium's suggestions for the command bar: switching to an open tab, the site search a row offers, and the open tabs an empty query lists. `ClairUI` couldn't drop them itself: the engine says that a row matches a tab in place of what the row is, and switches as it opens it. Chromium's own omnibox and its popup are Views and need a `BrowserView`, which a native window doesn't have. The rows and their pointer handling move out of `CommandBarPanelView` into `SuggestionRowsView`, which both hold. Cmd+L still opens the command bar: the author asked for the click alone.

## Risks / Trade-offs

- [Local pages change for everyone who updates] → The switch is one click away in the bar, and the release note names it.
- [`-isLocalURL:` is called for each tab's row] → It parses a URL and nothing more. `DeveloperModeModel` keeps the answer by URL if the tab list's performance test shows it.
- [The URL changes before the page does, since a tab's URL is its pending one] → The bar comes with the new URL, as the toolbar's host does, and the page's top moves then. If a cancelled load makes it flicker, the bar waits for the load to commit.
- [The row's buttons reach past a 27.5 pt row] → The layout test at the narrowest sidebar covers it; if they meet the favorites, the buttons shrink to the compact row's 28 pt.
- [Two yellow marks on rows] → The shared ring is solid and wins; the outline is dashed with near black.
- [An older engine under a newer `ClairUI`] → Can't ship: the engine key covers `ClairHost.h`.

## Migration Plan

The preference is new, so nothing is migrated. Going back to an earlier version leaves two unused keys.
