# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for what Arc does and its measurements.

- **The folder's row** is `FolderCell`, a cell of the sidebar's table. Its `box` hovers through a `HoverTracker`, which ends the hover when the row moves from under the pointer or is hidden, and, unless it `staysWithoutKey`, when its window stops being key.
- **The folder's tabs** are in the `ClairFolder` snapshot. `PinsLogic.allPins` already walks nested folders and splits, in the sidebar's order.
- **A child window that takes the keyboard** exists: `ExtensionPopupWindow` can become key but not main, and watches for Esc and for clicks outside it. The tooltip's and the tab switcher's panels never become key.
- **A pinned row's button** is `PinsLogic.rowButton`, drawn by `RowButton`: − (`closeKeepingPin`) on the selected tab, × (`removePin`) on any other. A pinned split's row has one for both its pages.
- **A revealed sidebar** conceals when the pointer leaves it, unless `BrowserWindowModel.isSidebarPopoverOpen` (`SidebarRevealController`).

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`.

**Non-Goals:**
- Arc's exact look. The popover uses Clair's popovers' surface, with Arc's sizes, tuned by hand in task 2.5.
- A general "hover card" for other rows. A second use would be the time to generalise the controller.
- The command bar's matching or ranking. Arc's search here is plain text, and so is Clair's.

## Decisions

### D1. The popover is a child panel that can become key

`FolderPopoverPanel`, an `NSPanel` (borderless, non-activating, `canBecomeKey` true, `canBecomeMain` false, `.fullScreenAuxiliary`), added to the browser window with `addChildWindow(_:ordered: .above)` and made key as it shows, with the field its first responder. The browser window stays main.

- **What the browser window looks like meanwhile.** It isn't key, so `model.isWindowKey` would dim its sidebar and end the row's hover. The controller counts the panel as part of the window: `isWindowKey` stays true while the panel is key. *As built:* the panel adopts `StandsForParentWhileKey`, and `NSWindow.isKeyForHover` is true for a window whose child of that kind is key. `BrowserWindowController` sets `isWindowKey` from it, and `HoverTracker` asks it in place of `isKeyWindow`, with areas active always while the window isn't key itself, so every row of the window hovers meanwhile, not only the folder's: another folder's row has to, for "Another folder". *As checked (task 2.4):* the sidebar's labels keep their key shade through the change, frame by frame at 60 fps.
- **Giving the keyboard back.** The controller keeps the browser window's first responder as it shows the panel. As the panel goes, the browser window is made key again, and AppKit restores that responder. When a tab was chosen, the selection moves the focus as any selection does.
- **Alternative: a view in the browser window, over the page.** It couldn't reach past the window when the sidebar is revealed beside it, and it would need the overlay arrangements Peek has over the engine's view. Rejected.
- **Alternative: `NSPopover`.** It draws an arrow and closes by its own rules, which don't include "stay while text is typed". Rejected.
- **Alternative: take the keyboard only on a click in the field,** so that hovering never interrupts typing in a page. Arc takes it at once, and searching without a click is the point of the field. Rejected; D5 gives the keyboard back.

### D2. One controller per window owns the hover and the panel

`FolderPopoverController`, owned by the window's sidebar controller (*as built:* by `BrowserWindowController`, which the rows' `PinActions` already reach, as `folderRowHoverChanged` and `folderRowClicked`; `FolderPopoverPresenter` shows its panel):

```
            rest 500 ms              pointer leaves row and panel
 [idle] -----------------> [shown] ------- field empty ----------> [leaving] --150 ms--> [idle]
    ^   row hovered, folder   |  ^                                     |
    |   closed, has tabs      |  +------ pointer back on either -------+
    |                         +-- text typed --> [held] -- Esc, click outside, choice --> [idle]
    +----- any suppression (D6): at once, from any state
```

- **Times:** `Metrics.FolderPopover.delay` 500 ms, `grace` 150 ms and `fade` 50 ms, Arc's. *As checked (task 2.4):* the controller keeps them to the millisecond, on a run loop timer in its common modes (a task's sleep was given up on the way, with no measured difference). On the screen, recorded at 60 fps, the popover's first frame comes 700 to 850 ms after the row's hover, against Arc's 500: the browser window giving the panel the keyboard sets the engine working, which holds the frame back. Shown without the keyboard it came after about 580 ms. Neither building the panel during the rest nor taking the keyboard a turn later brought it closer, so it's left as it is: a difference to look at again with the engine.
- **A row crossed on the way** (*found in the probe*): AppKit can report a row the pointer passed over entering and leaving after the row it rests on entered. The controller keeps every row that reports the pointer, so that the other's leaving doesn't end the rest.
- **Held:** while the field holds text, the pointer doesn't count. Emptying the field goes back to [shown], or to [leaving] when the pointer is elsewhere.
- **Another folder's row**, with nothing typed, starts that folder's rest, and the first popover goes by its own grace. While held, other folders' rows do nothing.
- **The folder changes under it.** A `ModelEffect` reads the folder: when it opens, loses its last tab or is deleted, the popover goes; when its tabs change, the list follows, keeping the text, and the highlighted tab or else the row now in its place.

### D3. The list

`FolderPopoverList`, pure, turns a folder into rows: `allPins(folder.items)`, in its order, the sidebar's, each with its name or title, its URLs, its icon and its button.

- **Filtering** keeps the rows whose name, title, pinned URL or open page's URL contains the text, with `localizedStandardContains`, which ignores case and accents.
- **The views:** a search field over an `NSTableView` in a scroll view, with a view of the popover's own for a row: icon, title and, under the pointer, the button. *As tuned (task 2.5):* a magnifying glass before the field and a line under it, as in Arc's screenshots, on the `.popover` material, which lets a page show through as Clair's Site Control Center does. The table gives reuse, scrolling to the highlighted row and accessibility. The field's delegate sends Up, Down, Return and Esc to the list, as the command bar's does.
- **Not Arc's order.** Arc sorts by last use and shows the time under each title. Clair knows when an open tab was last used, but not a pinned tab whose page isn't open, so it would need a saved time and an engine change. The author left it out. A row has one line, at the sidebar's row pitch.
- **A split's page that isn't open** (*found in building*): the engine's `OpenPin` shows a pinned split with its leading page focused, so a click on the trailing page's row calls `openSplitPage`, which opens the split and, once its pages are bound, activates that page. While its tab is open, the row activates it directly.
- **Alternative: the sidebar's `PinCell`s,** as the first plan had. They bring renaming, drags and the split's chips, which the popover doesn't have. Rejected; the button and its rules are shared instead.

### D4. The buttons

A row shows `RowButton` with `PinsLogic.rowButton`'s glyph and tooltip under the pointer, without the ⌘W hint, since the keyboard is in the field. Arc's popover has no buttons; the author chose to have them, by the rule of Arc's sidebar. "Selected" is the tab the window shows, not the popover's highlighted row.

- **A click** calls `closeKeepingPin` or `removePin`, or `closeSplit(of:)` for the − on an open split's page, as the sidebar's split row does, and nothing else: the panel refuses first responder for the button, so the field keeps the keyboard and its text. The list then follows the model (D2).
- **The page of a split** has the split's button. `removePin` on either of its pins removes the split and closes its open pages, and − closes both and keeps it, as on the split's row in the sidebar. A button for one page would need a way to close one page of a pinned split and keep it, which Clair doesn't have: closing a pane takes it out of the split.
- **Removing the selected tab's page** with − changes the window's tab (`pinned-tabs`), and the popover stays: the new tab's page doesn't take the keyboard while the panel is key.

### D5. Its place and size

```
height = 48 (field) + 5 + Metrics.Row.pitch × min(tabs, 6), at most the window's height less 8 pt at each end
x      = sidebar's trailing edge + 5 pt, kept on the screen
y      = centred on the row, then moved to keep 8 pt inside the window's top and bottom
```

The height is worked out as the popover shows and kept while the user searches. When the folder's tabs change, it's worked out again. The frame is set by hand, as `TooltipWindow` does, and the inside is stack views and constraints (ADR 005).

### D6. What suppresses it

| Condition | How it knows |
|---|---|
| The folder is open, or has no tab at any depth | the model, in its `ModelEffect` |
| The window isn't key, and neither is the panel | `didResignKey` of either, once the other hasn't taken it |
| A drag | `NSEvent.pressedMouseButtons != 0` when the rest ends (*as built:* a drag that starts while the popover shows begins with a press outside it, which closes it, so the table's drag session isn't watched) |
| A menu, or a click outside the panel | a local monitor for mouse downs, as `ExtensionPopupWindow` has, and `NSMenu`'s tracking notifications for a menu opened otherwise. A row's own menu in the panel doesn't count: it's the menu that begins tracking while the current event is in the panel |
| A rename | `FolderCell.Content.rename != nil` |
| The command bar, a dialog or the tab switcher showing | the window's model (*as built:* the command bar from the model; a dialog, a sheet and the tab switcher from the window controller, when the rest ends; once shown, a dialog or a sheet takes the keyboard, which closes it) |

A mouse down on the row cancels the rest. The click that closes a folder then starts a new one, as in Arc; after Esc, only the pointer leaving the row does. *Found in the probe:* as the keyboard passes from the panel back to the window, the panel resigns before the window becomes key, and the row stopped hovering between the two, which counted as the pointer leaving it and brought the popover back. `HoverTracker` follows a change of key a turn later.

### D7. A revealed sidebar counts it as a popover

`BrowserWindowModel.isFolderPopoverShown`, set by the controller, joins `isSidebarPopoverOpen`, so the sidebar stays while the popover shows, also while text is held, and checks the pointer when it goes.

### D8. Text and accessibility

"Search \(name)…" is one lookup with the folder's name interpolated, and "No tabs matching that search" another. Copy Link reuses its string. The panel has the identifier `clair.folderPopover`, its field `clair.folderPopoverField` and its rows `clair.folderPopoverRow`. VoiceOver reads a row as its title, with its button as an action. VoiceOver users reach the same tabs by opening the folder.

## Risks / Trade-offs

- **[Resting the pointer on a folder takes the keyboard from a page]** → Arc's behavior. The popover needs half a second of rest, and leaves the keyboard where it was when it goes. What was typed meanwhile is in the field, not the page. If it annoys in use, D1's rejected alternative is a small change.
- **[The browser window flickers between key and not]** as the panel takes over → D1's `isWindowKey` rule, checked at 60 fps in task 2.4.
- **[The engine's page reacts to losing focus]**, such as a page closing its own menu on blur → the same happens for any key child window, such as an extension's popup. Accepted.
- **[× sits where a click would choose the tab]** → it's only under the pointer, at the trailing end, as in the sidebar, and Restore Last Closed Tab brings the pin back.
- **[The runtime suite can't hover]** reliably for half a second on hosted runners → the tooltip tests already rely on XCUITest's `hover()`; if it proves unreliable, the runtime test is cut to what unit tests can't cover, such as the keyboard's return.
