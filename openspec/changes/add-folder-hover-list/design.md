# Design

## Context

See `proposal.md` for the motivation, and `dia-reference/README.md` for what Dia does and its measurements.

- **The folder's row** is `FolderCell`, a cell of the sidebar's table. Its `box` hovers through a `HoverTracker`, which ends the hover when the row moves from under the pointer, is hidden, or its window stops being key, and keeps it through a drag. `hoverChanged()` shows the pill and the − button.
- **The folder's tabs** are in the `ClairFolder` snapshot (`items`: pins and splits, in order). `PinsLogic.pinnedRows` lists under a closed folder only some of them (`tab-folders`, "What a closed folder lists", from `nest-tab-folders`).
- **Rows** are `PinCell` and `SplitCell`, given a `TabListContent`. A press on a row goes through the table (`TabListPress`), which calls `PinActions.openPin` or `SplitRows.open`.
- **Windows over the browser window** are child windows of it: the tooltip (`TooltipWindow`, which ignores the mouse), the tab switcher's panel and the extension popup. `TooltipCenter` has the pattern for one thing shown after a rest: one owner, a pending task, and a click that puts it away.
- **A revealed sidebar** conceals when the pointer leaves it, unless `BrowserWindowModel.isSidebarPopoverOpen` (`SidebarRevealController`).

Nothing here needs the engine: the list reads snapshots `ClairUI` already has and calls actions it already has.

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`.
- No new code path for a pinned row: the list shows the sidebar's own cells.

**Non-Goals:**
- Dia's look. The list uses Clair's row metrics and its popovers' surface, tuned by hand in task 2.6.
- Menus, drags and renaming in the list, and a keyboard way to open it.
- A general "hover card" for other rows. The controller is the folder list's own; a second use would be the time to generalise it.

## Decisions

### D1. The list is a child panel of the browser window

`FolderListPanel`, an `NSPanel` (borderless, non-activating, never key or main, `.fullScreenAuxiliary`), added to the browser window with `addChildWindow(_:ordered: .above)` while it shows, as the tooltip's window is. It takes the mouse, unlike the tooltip. Because it never becomes key, the browser window stays key, so the folder's row keeps hovering under `HoverTracker`'s key-window rule, and the page keeps its focus.

It is made on first show and kept, and ordered out when the list goes. `TooltipCenter`'s note applies: a hidden panel isn't touched while it's hidden.

- **Alternative: a view in the browser window, over the page.** The page is the engine's view and its layers; Clair's views over it need the overlay arrangements Peek has, and can't reach past the window's edge when the sidebar is revealed beside it. Rejected.
- **Alternative: `NSPopover`.** It becomes key, draws an arrow and its own chrome, and closes on its own rules (transient behavior), none of which match. Rejected.

### D2. One controller per window owns the hover and the panel

`FolderListController`, owned by the window's sidebar controller, with one entry point for cells:

```
FolderCell.hoverChanged()  -->  controller.rowHover(folderID, isHovered, rowFrameInWindow)
panel content's HoverTracker -->  controller.panelHover(isHovered)

            rest 300 ms            pointer leaves row and panel
 [idle] -----------------> [shown] ----------------------------> [leaving] --100 ms--> [idle]
    ^   row hovered, folder           ^                              |
    |   closed, not empty             +---- pointer back on either --+
    +----- any suppression (D5): at once, from any state
```

- **The rest:** `Metrics.FolderList.delay`, 300 ms, Dia's. A pending task, cancelled when the row's hover ends, as `TooltipCenter.scheduleOwner` does.
- **The grace:** `Metrics.FolderList.grace`, 100 ms, between the pointer leaving one and the list going, cancelled when it enters the other. Dia shows no delay when the pointer leaves the list for the page, but its list survives the 4 pt between row and list, and Clair's gap is the same size. One grace for both directions keeps the state machine small; 100 ms is short enough to read as "at once".
- **Another folder:** a row hover for a different closed folder, while shown, starts that folder's rest. The first list goes by its own grace, so moving down a column of folders doesn't flash every list.
- **The folder changes under it.** The controller reads the folder from the model in a `ModelEffect`: when it opens, empties, or is deleted, the list goes; when its tabs change, the panel's content is given the new rows.
- **Alternative: a safe triangle towards the list**, as menus have for submenus. The list is beside the row, level with it, so the pointer's path to it is horizontal and never crosses another folder's row. Not needed.
- **Alternative: `TooltipCenter` shows it.** The tooltip is text that ignores the mouse and goes on any click; the list takes clicks and has a second hover. Sharing would bend both.

### D3. The rows are the sidebar's cells in a stack view

The panel's content is a `ScrollView` holding a vertical `NSStackView` of `PinCell`s and `SplitCell`s, each given the `TabListContent` the sidebar would give that pin or split at depth 0 (no folder indent). The cells already draw the active pill, the open-page state, the hover pill and their buttons (−, the speaker, Back to Pinned URL), and those buttons call `WindowActions` as in the sidebar, so they work in the list unchanged.

- **Rows:** `PinsLogic.folderListRows(_ folder:)`, every item of the folder as a row, in order. It differs from `pinnedRows` only in not filtering by open page.
- **A click:** the content view takes `mouseUp` on a cell's `box` and calls the same select the table's press does (`openPin`, `SplitRows.open`), then tells the controller to close. No press animation, drag threshold or rename, so none of `TabListPress`.
- **The rows' buttons** are the cells' own: − ("Close and Keep Pinned") on a tab whose page is open, selected or not, and × ("Remove Pin") on one whose page isn't (`PinsLogic.rowButton`). A click on one is the button's, not the row's, so it neither selects the tab nor closes the list. The list then follows the model (D2): the removed row goes, and the list with the folder's last tab.
- **No menu:** the content view returns nil from `menu(for:)`.
- **The size** is the stack's: `Metrics.FolderList.width` wide, 228 pt, the sidebar's default (`SidebarState.defaultWidth`), and as tall as its rows at `Metrics.Row.pitch`, plus 5 pt above and below, capped at the browser window's content height less 8 pt at each end. Past the cap, the scroll view scrolls.
- **Alternative: a second `TabListTable`.** The table brings drags, drop places, presses, sliding folders and row reuse, all of which the list would have to switch off. Rejected.
- **Alternative: new, simpler row views**, as Dia's (icon, title, ×). Two looks for one pinned tab, and the open-page and split states to draw again. Rejected.

If a cell turns out to depend on its table (its row view, the table's tracking), task 2.2 lifts that dependency into the cell's `Content` rather than copying the cell.

### D4. Its place comes from the row's frame

On show, and when the window resizes or moves while shown:

```
x = sidebar's trailing edge in screen coordinates + Metrics.FolderList.gap (4 pt)
y = the folder row's top, less 5 pt (the list's top padding), so the first row is level with the folder's
    then moved up until the list's bottom is 8 pt above the window's bottom edge,
    and never above 8 pt below the window's top edge
```

- **The sidebar's edge**, not the row's: the row is inset, and a revealed sidebar's edge is where it floats.
- **Inside the window's frame vertically**, by the spec. Horizontally it is over the page, and may pass the window's trailing edge when a wide sidebar leaves the page narrower than the list: a child window isn't clipped to its parent. It is kept on the screen, as `TooltipWindow` keeps the tooltip.
- **Frames by hand:** a window's frame is set with `setFrame`, as `TooltipWindow` does. Inside the panel, layout is the stack view's and constraints (ADR 005).
- **Scrolling the sidebar** moves the row from under the pointer, which ends its hover (`HoverTracker`), so the list goes by its grace. No tracking of the row's frame while shown is needed.

### D5. What suppresses it

The controller asks, before showing and while shown:

| Condition | How it knows |
|---|---|
| The folder is open, or has no items | the model, in its `ModelEffect` |
| The window isn't key | the row's hover ends (`HoverTracker`) |
| A drag | `NSEvent.pressedMouseButtons != 0` when the rest ends, and the table's drag session beginning while shown |
| A menu | a mouse down on the row: the controller hides on any `leftMouseDown` or `rightMouseDown` outside the panel, with a local monitor while pending or shown, as `TooltipCenter.watchClicks` |
| A rename | `FolderCell.Content.rename != nil`, which the cell passes as "not hovered" |
| The pinned section collapsed | folder rows aren't shown at all |

The mouse-down rule covers the folder's own click (which opens it), its − button and its context menu in one place. After a mouse down, the list doesn't come back until the pointer leaves the row and returns, as a tooltip doesn't.

### D6. A revealed sidebar counts the list as a popover

`BrowserWindowModel.isFolderListShown`, set by the controller, joins `isSidebarPopoverOpen`. `SidebarRevealController` then keeps the sidebar while the list shows and checks the pointer when it goes, with no change of its own. The list's own grace (D2) runs first, so leaving the list for the page hides the list after 100 ms and then conceals the sidebar by its usual delay.

### D7. Fades

Alpha 0 to 1 over 0.07 s on show and back on hide, Dia's, with `NSAnimationContext`, and none with Reduce Motion (`NSWorkspace.accessibilityDisplayShouldReduceMotion`).

### D8. The surface

A rounded rectangle in the popovers' material and border, with a shadow, drawn by the panel's content view in its own bounds, with a margin around it for the shadow as `TooltipContentView` has. The corner radius, the shadow and the padding are tuned by hand against Dia's screenshots and Clair's other popovers in task 2.6, in Light and Dark Mode and in an incognito window, whose appearance the panel takes from its parent window.

### D9. Accessibility and tests' identifiers

The list is reachable only by the pointer, so VoiceOver users open the folder instead; the panel is still a real window with real rows, which read as in the sidebar. The panel's content has the identifier `clair.folderList`, and its rows keep `clair.pinRow`, so the runtime suite finds them inside it.

No new text: the list has no title and no buttons of its own, so the string catalog doesn't change.

## Risks / Trade-offs

- **[A cell depends on its table]** → D3's note: lift the dependency into `Content`. Found in task 2.2, before the panel exists.
- **[The hover flickers at the row's edge]**, since the row and the list are separated by the sidebar's padding and the 4 pt gap → the 100 ms grace; task 2.5 records the crossing at 60 fps with real pointer moves.
- **[The list shows when nobody wants it]**, as the pointer rests on a folder on the way elsewhere → the 300 ms rest, Dia's, and the list never covers the sidebar itself. If it annoys in use, a setting is a later change.
- **[The runtime suite can't hover]** in a way `HoverTracker` sees on hosted runners → `HoverTracker.pointerIsOverForTests` covers the unit tests; the runtime test uses XCUITest's `hover()`, which the existing `hover-folder` capture and tooltip tests already rely on. If it proves unreliable for a 300 ms rest, the runtime test is cut down to the unit tests' ground and the probe check in 2.5 stands for it.
- **[A child window in full screen]** → the panel is `.fullScreenAuxiliary`, as the tooltip's; task 2.5 checks full screen.

## Open Questions

- Whether the list's rows should offer the pinned tab's menu. Left out; it can be added without changing what is here.
