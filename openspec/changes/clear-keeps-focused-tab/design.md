# Design

## Context

`clair::ClearToday(space)` closed every Today tab of a Space through the close flow, for regular profiles only, from `-[ClairHost clearTodayInSpace:]`. `ClairUI` refused it in windows without pins. An incognito or guest window lists its own tabs only, under a private Space ID.

## Decisions

1. **Clear is a command of the window, not the app.** The tab it keeps is the row the window shows, so the command moves to `ClairBrowser` (`-clearToday`) and `ClairBrowserWindow::ClearToday()`. The alternative, passing the tab to keep from `ClairUI`, has `ClairUI` decide what a row is (a split's panes, a Peek's parent, a still), which the engine already knows (`HighlightedRow()`, `RowOf()`).
2. **The kept row is the one the window shows or highlights,** so a still of a tab another window took counts, as it is what the user sees focused. Tabs other windows show are not kept: only the window Clear was used in says what the user is reading.
3. **"Only one" means nothing else to clear.** When no Today tab but the kept row's is left, Clear closes that row through `CloseTab()`, so every rule of closing the active tab holds unchanged, the emptied Space's new tab page and an incognito window closing with its last tab included.
4. **The same code serves incognito windows:** `SpaceTabs()` already lists a private window's own tabs. Guest windows are kept out by `ClairUI` (`PinsLogic.hasClear`), as the menu's state is its decision.
5. **One `ClearButtonView` in two places.** The badge's Clear differs from the divider's in look only (no arrow, a fill under the pointer, white under a press), so it is the same button with a `Place`, and the fade moves into the button for both.

## Risks

- A leave-page confirmation the user cancels leaves that tab open, as before.
- At the 164 pt sidebar the badge's label is cut short before it reaches Clear; a lower-priority constraint keeps a narrower row sound.
