# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for Arc's sizes, colours and timing.

- **The plus button** is an `IconButton` in `SidebarFooterView` with `makeMenu`, which makes it a pull-down: the menu opens on the press, `SpacesLogic.plusMenu(showsSpaces:)` gives its items, and VoiceOver reads it as a menu button. It hides while the New Space form shows.
- **A child panel that takes the keyboard** exists since `add-folder-hover-list`: `FolderPopoverPanel` is borderless, can become key but not main, and adopts `StandsForParentWhileKey`, so the browser window is still drawn as key and its rows still hover. `FolderPopoverPresenter` shows it, fades it and gives the keyboard back.
- **The downloads list** beside it is an `NSPopover` on a `PopoverAnchorView`, with the system's arrow.
- **A revealed sidebar** stays while `BrowserWindowModel.isSidebarPopoverOpen`.
- **The folder's row** places its icon with `placeLeading(icon, inset:gap:)` in `FolderCell`, both from `Metrics.Row`, less the icon's overhang over a favicon's place.
- **The runtime suite** chooses from the plus menu in three helpers, through `plus.menuItems["New Space…"]` and `["New Folder"]`. `compare.sh` has the state `menu-new`.

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`, with Arc's sizes and timing from `arc-reference/`.

**Non-Goals:**
- A general popover menu for Clair's other menus. The rows' view and the surface with its arrow are written so a second use could take them, but nothing else moves to them here.
- Arc's Space colour. The tint is the Mac's accent colour.
- Changing the downloads list's popover.

## Decisions

### D1. A child panel of Clair's own, not `NSPopover` or `NSMenu`

`PlusMenuPanel`, an `NSPanel` like `FolderPopoverPanel` (borderless, non-activating, `canBecomeKey` true, `canBecomeMain` false, `.fullScreenAuxiliary`, `StandsForParentWhileKey`), a child of the browser window, key while it shows.

- **Why key:** Up, Down, Return and Esc then reach it as plain key events, and a click elsewhere or another app taking the keyboard ends it through the window resigning key, which is how the folder's popover already closes.
- **Alternative: `NSPopover`.** Its arrow sits at the middle of the anchor's edge and keeps a distance from the popover's corner that the system sets, its corners and shadow are the system's, and its surface is a material. Arc's arrow is 19 pt from the corner on an opaque surface. Rejected.
- **Alternative: `NSMenu` with views for items.** No arrow, the system's width and padding, and no fade. Rejected.
- **Alternative: a view in the sidebar.** At 164 pt the sidebar is narrower than the popover, which has to reach over the page, where the engine's view is. Rejected.

### D2. The surface and its arrow are one drawn shape

The panel's content view draws one path, the rounded rectangle joined to the arrow, filled with the surface's colour, and the panel takes its shadow from that shape (`hasShadow`, invalidated when the shape changes). The arrow is part of the content view, so the panel's frame is the body plus the arrow's height.

- **As built:** the window's shadow drew a grey rim round the shape, which Arc's popover hasn't, so the panel has none and `PlusMenuSurfaceView` draws a soft shadow of its own (`Metrics.PlusMenu.shadow…`), in a transparent room 24 pt wide all round the popover: the panel's frame is the body, the arrow and that room. A press in the room is outside the popover and closes it; the content view's accessibility frame leaves the room out. The arrow is one outline with the body, its sides curving out of the body's edge into a rounded tip, as the author asked: drawn as a triangle against the body, it looked added on.

- **As built, the colours** are `PlusMenuFill`, beside the view, and were tuned beside `arc-reference/` and by the author: an opaque `#FBFBFD` in Light Mode; in Dark Mode a dark grey, `#242428`, lighter than the sidebar with a white hairline at 10% along the outline, since a near black blended into the dark sidebar, where the shadow doesn't show; the highlight and the line the accent colour mixed into the surface by 30%, or 43% in Dark Mode; the titles and icons black or white; the shortcut, "⌘ T" with Arc's space, the accent mixed by 55% in Light Mode and white at 33% in Dark Mode. The icons are 16 pt semibold symbols.
- **Colours** are in `Metrics.PlusMenu` or beside `SidebarFill`, resolved for the appearance: an opaque surface (`#FBFBFD` light; a near black in Dark Mode, without Arc's navy, which is its Space's colour), the highlight and the line from `controlAccentColor` mixed into the surface to Arc's strength, the titles and icons `labelColor`, and the shortcut a lighter tint in Light Mode and a grey in Dark Mode. They are tuned beside `arc-reference/` in task 2.5.
- **The panel takes the browser window's appearance,** as the folder's popover does.

### D3. Rows are a stack of views, not a table

Three rows at most: an `NSStackView` of `PlusMenuRow` views and a line, in the content view. Each row is an icon (`NSImageView.symbol`), a title (`NSTextField.label`, 13 pt semibold) and an optional shortcut label, 40 pt tall. The highlight is one layer the content view moves behind the highlighted row.

- **The items** stay `SpacesLogic.plusMenu(showsSpaces:)`. Each case gains its symbol, title and shortcut there or in a small extension, so the view has no `switch` of its own over what a row does but the action.
- **As built:** the content view, `PlusMenuView`, is given its items as it's made rather than reading `showsSpaces` from the model: `showsSpaces` follows the window's profile, a `let` of the model, so it never changes while a popover shows, and an observation test of it (task 2.1) would have nothing to observe.
- **The highlight** is state of the content view: `highlighted`, optional, starts at the last row. The pointer over a row sets it, and the pointer leaving the rows clears it, as in Arc. Up and Down step over the rows and go round. With none, Up, Down and Return do nothing, as in Arc, and Esc still closes.
- **⌘T** is drawn as text in the row. While the panel is key, ⌘T itself still reaches the main menu, which opens the command bar; the panel closes as it loses key.
- **Alternative: `NSTableView`,** as the folder's popover. It earns its keep there with scrolling and reuse; three fixed rows need neither.

### D4. Place: the button's trailing edge, kept in the window

Pure, in `Metrics.PlusMenu` or `PlusMenuLogic`, from the button's frame and the window's frame on screen:

- The body's bottom is 16 pt above the button's top. The arrow hangs 5 pt below the body, into that gap.
- The body's trailing edge is the button's. If that puts its leading edge before the window's leading edge plus 6 pt, it moves to start there, as Arc's does (`arc-reference/menu-narrow-light.jpg`).
- The arrow's tip is at the button's centre or 19 pt before the body's trailing edge, whichever comes first. That gives Arc's two measurements: 3 pt before the centre while the trailing edges line up, and the centre once the body has moved.
- In a right-to-left layout the same holds mirrored.

At 164 pt the body starts 6 pt inside the window and reaches 52 pt over the page.

### D5. The button opens on the press and gains an "open" look

`SidebarFooterView` drops `plus.makeMenu`. `IconButton` gains `onPress`, called from `mouseDown` in place of the click's tracking, which sets `model.isPlusMenuOpen`. A `ModelEffect` shows and closes the panel from it, since showing a window isn't for a layout pass.

- **As built:** the press shows the panel at once, through `WindowActions.plusMenuPress(_:on:)` to `PlusMenuPresenter`, which sets `model.isPlusMenuOpen`; an event handler isn't a layout pass either. Going through a `ModelEffect` would show the panel a turn later, inside the button's own tracking of the pointer, where the drag and the release can already be waiting. The footer turns its glyph from a `ModelEffect` on `isPlusMenuOpen`, and the presenter closes the panel from one on the New Space form, the command bar and the sidebar hiding.

- **Opens on the press,** as Arc's and as the pull-down it replaces. After showing the panel, the button follows the pointer itself until the release (`window.trackEvents` for dragged and up events), handing the pointer's place to the panel's content view, which highlights the row under it. A release over a row chooses it. A release anywhere else closes it and chooses nothing, as in Arc, the button included, unless the release ends a quick click: one within `Metrics.PlusMenu.clickTime` of the press, with the pointer still on the button, leaves the popover open, as a system pull-down does. The time starts at 0.3 s and is set beside Arc in task 2.4.
- **The press that closes.** With the panel key, a press on the button first makes the panel resign key, which closes it, and would then open it again. The button ignores a press while the menu is open or was closed by this same event, as `downloads.ignoresClicks` does for its popover.
- **As built:** the click monitor of D6 takes every press in the browser window while the popover shows, the button's included, before AppKit hands it to the window, so the press closes the popover and never reaches the button. The presenter also ignores a press that begins while it's open.
- **The ×** is the plus's layer turned 45°, an animation transform on the glyph's layer, which the layout rules allow. As built, the plus is the pinned section's chevron's `RotatingGlyphView`, moved to a file of its own, tinted by its button and given a delay. It starts 100 ms after the popover starts to show and takes 70 ms; on closing it starts 60 ms after the fade starts and takes 50 ms. With Reduce Motion the transform is set without an animation.
- **No hover fill while open:** `IconButton` gains a flag for it, read where it updates its fill and its tooltip.
- **No tooltip at all,** as Arc's, at the author's request while the change was built: the footer turns the button's tooltip off (`showsTooltip`), and "New" stays its VoiceOver title.
- **Accessibility.** The button keeps the role of a menu button and the title "New", now stated by `SidebarFooterView` and not implied by `makeMenu`. The panel's content view has the role of a menu, and each row that of a menu item, with the identifiers `clair.plusMenu`, `clair.plusMenu.newSpace`, `clair.plusMenu.newFolder` and `clair.plusMenu.newTab`. `accessibilityPerformPress` on a row chooses it.

### D6. Showing and closing

`PlusMenuPresenter`, owned by `BrowserWindowController` beside `folderPopoverPresenter`:

- **Showing:** keeps the browser window's first responder, places the panel (D4), adds it as a child, makes it key and fades it in over 50 ms, growing from 0.96 at the arrow's tip. Sets `model.isPlusMenuOpen`, which `isSidebarPopoverOpen` counts.
- **Closing without a choice** (Esc, the panel resigning key, the footer or the button hiding, the window closing): fades out over 50 ms, makes the browser window key again, and AppKit restores its responder.
- **Closing with a choice:** closes first, without waiting for the fade, then calls the action, so the New Space form, the folder's name field or the command bar takes the keyboard from the browser window and not from a panel on its way out.
- **A click outside does nothing else,** as in Arc. The panel resigns key on the press. The view under it gets the click as the first click in a window that wasn't key; the presenter swallows that one event with a local monitor it holds only while the panel shows, which also catches clicks in the browser window that AppKit wouldn't treat as key-changing.
- **The folder's popover** doesn't show while the plus menu is open: `FolderPopoverController`'s suppressions gain `isPlusMenuOpen`, beside "while a menu is open".
- **Reduce Motion:** no fade, no growing, no turning.

### D7. The folder's gap

The author's screenshots give 6.5 pt from an open folder's icon to its name in Arc and 5.5 pt in Clair, with the icon and the text the same size in both.

A third screenshot, of Arc's sidebar with closed folders above a tab, says which of the two is out of place. In Arc the folder's name starts where the tab's title does (89 to 90 px against 91 px at 2 px per point, the difference being the bold letters' side bearing), and the closed icon, 19 pt wide, is centred on the favicon. Its ink ends 9.5 pt before the name. So the name stays where `FolderCell` has it, lined up with the tabs' titles, and the icon is what moves: 1 pt towards the leading edge in Clair, at least while it's open.

A fourth, of an open folder in Arc above a tab, agrees: the name again starts where the title does, the open icon's ink starts where the closed one's does and reaches 3 pt further towards the name, and it starts 28.5 to 29 pt before the name, against 28 pt in Clair's screenshot.

Task 3.1 measures Clair's closed icon the same way before moving anything, since only its open icon has been compared: if the closed one already ends 9.5 pt before the name, the open drawing alone is 1 pt off inside `FolderIconView`; if it's 8.5 pt, the icon's place is. No requirement changes either way.

- **Measured:** in the test copy, at 2 px per point, the closed icon's ink ended 8.5 pt before the name and the open one's 5.5 pt, with the name starting where a tab's title does (both at 44 pt from the window's edge). So the icon's place was 1 pt off: `FolderCell` places it `Metrics.Folder.iconLead`, 1 pt, before a favicon's middle and keeps the name where it was. Measured again after: 9.5 pt closed and 6.5 pt open, the name still at the tab title's 44 pt.

## Risks / Trade-offs

- [A key child panel delays its first frame: the folder's popover measured 200 to 350 ms late, from the engine's work as the browser window loses key] → Measure in task 2.4 at 60 fps. Here the panel shows on a press, where the folder's waited 500 ms first, so the delay is the whole wait. If it's over about 100 ms, show the panel before making it key, or keep the browser window key and take the keys with a local monitor.
  - **Measured** in a virtual Mac, which lags while the probe drives it: Clair's log had the press reach the button 2 ms after the event and the panel drawn 12 to 40 ms after it, while the recordings showed the first frame 100 to 350 ms after the press, the 50 ms fade already over. Showing the panel and making it key a turn, or 300 ms, later changed nothing, so the lag is the virtual Mac's screen and the panel is made key as it shows. Recheck on a Mac of its own.
- [The runtime suite's helpers find menu items of the button] → They change to the rows' identifiers in the same commit as the button (task 3.3), and `quality.yml` runs on the branch before merging.
- [VoiceOver may not announce a panel's menu role as it does a real menu] → Checked by hand in task 2.4; the fallback is the role of a list with buttons.
- [The accent colour mixed to Arc's strength may read weakly for Graphite] → Tuned with Blue, Green and Graphite in task 2.5.
