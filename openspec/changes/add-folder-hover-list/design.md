# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for what Arc does and its measurements.

- **The folder's row** is `FolderCell`, a cell of the sidebar's table. Its `box` hovers through a `HoverTracker`, which ends the hover when the row moves from under the pointer or is hidden, and, unless it `staysWithoutKey`, when its window stops being key.
- **The folder's tabs** are in the `ClairFolder` snapshot. `PinsLogic.allPins` already walks nested folders and splits, in the sidebar's order.
- **A child window that takes the keyboard** exists: `ExtensionPopupWindow` can become key but not main, and watches for Esc and for clicks outside it. The tooltip's and the tab switcher's panels never become key.
- **When a tab was last shown** is `ClairSpaceTabs::LastUsed`, kept on the open tab and in its session entry, for closing idle Today tabs. A pinned tab whose page isn't open has no time.
- **A revealed sidebar** conceals when the pointer leaves it, unless `BrowserWindowModel.isSidebarPopoverOpen` (`SidebarRevealController`).

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`.

**Non-Goals:**
- Arc's exact look. The popover uses Clair's popovers' surface, with Arc's sizes, tuned by hand in task 3.5.
- A general "hover card" for other rows. A second use would be the time to generalise the controller.
- The command bar's matching or ranking. Arc's search here is plain text, and so is Clair's.

## Decisions

### D1. The popover is a child panel that can become key

`FolderPopoverPanel`, an `NSPanel` (borderless, non-activating, `canBecomeKey` true, `canBecomeMain` false, `.fullScreenAuxiliary`), added to the browser window with `addChildWindow(_:ordered: .above)` and made key as it shows, with the field its first responder. The browser window stays main.

- **What the browser window looks like meanwhile.** It isn't key, so `model.isWindowKey` would dim its sidebar and end the row's hover. The controller counts the panel as part of the window: `isWindowKey` stays true while the panel is key, and `FolderCell`'s tracker gets `staysWithoutKey` while its popover shows.
- **Giving the keyboard back.** The controller keeps the browser window's first responder as it shows the panel. As the panel goes, the browser window is made key again, and AppKit restores that responder. When a tab was chosen, the selection moves the focus as any selection does.
- **Alternative: a view in the browser window, over the page.** It couldn't reach past the window when the sidebar is revealed beside it, and it would need the overlay arrangements Peek has over the engine's view. Rejected.
- **Alternative: `NSPopover`.** It draws an arrow and closes by its own rules, which don't include "stay while text is typed". Rejected.
- **Alternative: take the keyboard only on a click in the field,** so that hovering never interrupts typing in a page. Arc takes it at once, and searching without a click is the point of the field. Rejected; D5 gives the keyboard back.

### D2. One controller per window owns the hover and the panel

`FolderPopoverController`, owned by the window's sidebar controller:

```
            rest 500 ms              pointer leaves row and panel
 [idle] -----------------> [shown] ------- field empty ----------> [leaving] --150 ms--> [idle]
    ^   row hovered, folder   |  ^                                     |
    |   closed, has tabs      |  +------ pointer back on either -------+
    |                         +-- text typed --> [held] -- Esc, click outside, choice --> [idle]
    +----- any suppression (D6): at once, from any state
```

- **Times:** `Metrics.FolderPopover.delay` 500 ms, `grace` 150 ms and `fade` 50 ms, Arc's.
- **Held:** while the field holds text, the pointer doesn't count. Emptying the field goes back to [shown], or to [leaving] when the pointer is elsewhere.
- **Another folder's row**, with nothing typed, starts that folder's rest, and the first popover goes by its own grace. While held, other folders' rows do nothing.
- **The folder changes under it.** A `ModelEffect` reads the folder: when it opens, loses its last tab or is deleted, the popover goes; when its tabs change, the list follows, keeping the text and the highlighted tab.

### D3. The list

`FolderPopoverList`, pure, turns a folder into rows: `allPins(folder.items)`, each with its name or title, URL, icon and `lastShown`, sorted by `lastShown` descending. The sort is stable and puts nil last, so tabs never shown keep the sidebar's order. A tab a window shows now counts as shown now.

- **The order is taken as the popover shows**, so rows don't move under the pointer while a page in another window is shown. The times are formatted then too.
- **Filtering** keeps the rows whose name, title or URL contains the text, with `localizedStandardContains`, which ignores case and accents.
- **Times** come from `RelativeDateTimeFormatter`, and anything under a minute reads as "now" does in its named style. No string of Clair's own joins a number to a unit.
- **The views:** a search field over an `NSTableView` in a scroll view, 45 pt a row, with a view of the popover's own for a row: icon, title, time. The table gives reuse, scrolling to the highlighted row and accessibility. The field's delegate sends Up, Down, Return and Esc to the list, as the command bar's does.
- **Alternative: the sidebar's `PinCell`s,** as the first plan had. They have no second line, and they bring buttons and renaming the popover doesn't have. Rejected.

### D4. When a pinned tab was last shown is saved

The Local State pref `clair.pin_times`, `{ "<pin uuid>": <microseconds> }`, read and written by `ClairPinStore` beside `clair.closed_groups`. Like it, the pref is this Mac's and outside the pins' records, so showing a tab doesn't rewrite a record a later sync would send.

- **Written** when a pin's tab stops being shown, when its page closes and when Clair quits, from `ClairSpaceTabs::LastUsed`. Local State batches its writes.
- **Removed** with the pin, and kept in a `Removal` so Restore brings it back. Duplicate copies no time, and an import gives none.
- **The contract:** `ClairPin` gains `lastShown`, a nullable `NSDate`.
- **A private window** has no pins, so nothing is written from one.
- **Alternative: the profile's history,** by URL. It may be cleared or off, and the pin's page is often at another URL than its pinned one. Rejected.

### D5. Its place and size

```
height = 48 (field) + 5 + 45 × min(tabs, 6), at most the window's height less 8 pt at each end
x      = sidebar's trailing edge + 5 pt, kept on the screen
y      = centred on the row, then moved to keep 8 pt inside the window's top and bottom
```

The height is worked out as the popover shows and kept while the user searches. When the folder's tabs change, it's worked out again. The frame is set by hand, as `TooltipWindow` does, and the inside is stack views and constraints (ADR 005).

### D6. What suppresses it

| Condition | How it knows |
|---|---|
| The folder is open, or has no tab at any depth | the model, in its `ModelEffect` |
| The window isn't key, and neither is the panel | `didResignKey` of either, once the other hasn't taken it |
| A drag | `NSEvent.pressedMouseButtons != 0` when the rest ends, and the table's drag session beginning |
| A menu, or a click outside the panel | a local monitor for mouse downs, as `ExtensionPopupWindow` has. A row's own menu in the panel doesn't count |
| A rename | `FolderCell.Content.rename != nil` |
| The command bar, a dialog or the tab switcher showing | the window's model |

A mouse down on the row cancels the rest. The click that closes a folder then starts a new one, as in Arc; after Esc, only the pointer leaving the row does.

### D7. A revealed sidebar counts it as a popover

`BrowserWindowModel.isFolderPopoverShown`, set by the controller, joins `isSidebarPopoverOpen`, so the sidebar stays while the popover shows, also while text is held, and checks the pointer when it goes.

### D8. Text and accessibility

"Search \(name)…" is one lookup with the folder's name interpolated, and "No tabs matching that search" another. Copy Link reuses its string. The panel has the identifier `clair.folderPopover`, its field `clair.folderPopoverField` and its rows `clair.folderPopoverRow`. VoiceOver reads a row as its title and time. VoiceOver users reach the same tabs by opening the folder.

## Risks / Trade-offs

- **[Resting the pointer on a folder takes the keyboard from a page]** → Arc's behavior. The popover needs half a second of rest, and leaves the keyboard where it was when it goes. What was typed meanwhile is in the field, not the page. If it annoys in use, D1's rejected alternative is a small change.
- **[The browser window flickers between key and not]** as the panel takes over → D1's `isWindowKey` rule, checked at 60 fps in task 3.4.
- **[The engine's page reacts to losing focus]**, such as a page closing its own menu on blur → the same happens for any key child window, such as an extension's popup. Accepted.
- **[The pin times grow stale in number]** → they are pruned with the pins, on load and on removal.
- **[The runtime suite can't hover]** reliably for half a second on hosted runners → the tooltip tests already rely on XCUITest's `hover()`; if it proves unreliable, the runtime test is cut to what unit tests can't cover, the saved times and the keyboard's return.

## Migration Plan

Pins saved before have no time: they list last, in the sidebar's order, until shown. An older Clair ignores the pref.
