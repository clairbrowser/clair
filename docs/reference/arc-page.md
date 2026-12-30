# Arc: the page area

Split view, Peek, the navigation buttons and loading indicator, the command bar's delete button, the Site Control Center and the border around a shared tab. Sizes are in points. [The window](arc-window.md) has the first notes on each.

## Split view

Seen on 2026-11-25 in the owner's Arc, in Light Mode, in a 1920 × 976 pt window with the toolbar on.

**The panes.** The focused pane has a 2 pt accent ring and, with the toolbar on, a header with back, forward, reload, the host, pinned extensions, a reader button, the split button and ×. The other pane's header has back, forward, the link icon, the host and ×: no reload. It shows its hidden controls when the pointer comes near its header. A grabber sits in the 10 pt gap. With the toolbar off the sidebar keeps its URL field, and back, forward and reload move to the pane headers. The split button's tooltip is "Split View Options".

**Dragging a tab onto the page:**

![A pinned tab dragged over the trailing half of a page](pictures/split-drag-onto-page.jpg)

- The drag becomes a white portrait card with rounded corners, about **216 × 250 pt**, with the favicon centred above the title in bold, up to three lines, centred under the pointer.
- The drop zone is the half under the pointer: exactly the place the pane would take, half the page area less the 10 pt gap. It has a **2 pt border in the accent colour** with rounded corners, and a fill of the accent colour at very low opacity over the window background (about 4%: 216, 202, 207 outside and 206, 199, 213 inside, with a purple accent).
- The page slides to the other half, with its card and toolbar, 10 pt from the zone: here from 228–1910 pt to 228–1064 pt. The slide takes about **200 ms, ease-out** (most of the distance in the first 100 ms).
- Moving to the other half moves the zone at once, and the page slides across through its full width, again in about 200 ms.
- Back over the sidebar, the zone goes, the page slides back to full width in about 200 ms, and the card turns back into the tab's row.
- A pinned tab dropped this way makes a Today split, selected, with the trailing pane focused; the pinned tab's row stays where it was.

**The split's row.** In a sidebar of about 228 pt, the row is inset about 4 pt, and each chip takes half of it, about 99 pt, 3 pt apart, its title truncated with "…". Under the pointer:

| Picture | Shows |
|---|---|
| [split-today-hover.jpg](pictures/split-today-hover.jpg) | A Today split that isn't shown: the two chips separated by a thin divider, and one × at the row's trailing end, which closes both its tabs. |
| [split-today-selected-hover.png](pictures/split-today-selected-hover.png) | A Today split that is shown: the row is white, each chip is a grey pill with its own × at its trailing end, the titles cut to "…", and the row's end has no button. |
| [split-pinned-selected-hover.jpg](pictures/split-pinned-selected-hover.jpg) | A pinned split that is shown: the row is white, each chip is a grey pill with no × of its own, and − (Close and Keep Pinned) sits at the row's trailing end, the trailing chip narrowed to make room. |
| [split-pinned-unselected-hover.png](pictures/split-pinned-unselected-hover.png) | A pinned split that isn't shown: the row has the hover tint, the chips have no pill and a thin divider between them, and one × sits at the row's trailing end. |

[The sidebar's rows](arc-sidebar-rows.md#pinned-rows-under-the-pointer) has the chips' widths with a recording dot.

**The row's menu** is one menu for the whole split, wherever the row is right-clicked. On a pinned split: Share Split View…, Separate All Tabs, Add Tab…, Convert to Vertical Split View, a "Tab Options" heading with a submenu per page, Change Icon…, Rename…, Duplicate, Move to ›, Archive Item and Close (⌘W). Rename… names the split, and Close closes both its tabs.

**Pinned and favorited splits:**

- A split can be pinned or favorited as one item, and shows as one in both places. Cmd+D on a Today split pins it as one row at the end of the pinned section.
- A favorited split that isn't shown is one tile divided into two segments, each with its page's icon ([split-favorite.jpg](pictures/split-favorite.jpg)). Shown, the tile is white, with a ring blending from the leading page's icon colour to the trailing page's ([split-favorite-selected.jpg](pictures/split-favorite-selected.jpg)).
- Separating a pinned or favorited split leaves both pages pinned, or both favorited.
- A pinned or favorited split offers no Back to Pinned URL.

**Closing one pane of a pinned split:**

- The closed page leaves the pinned item: the pinned split becomes a single pinned tab of the other page, in the split's place, selected, with its − button. Clicking it doesn't bring the closed page back.
- Restore Last Closed Tab brings the page back, and the item is a pinned split again with both pages.
- Closing the pane of a pinned tab in a Today split is different: the pin stays as it was, and the Today tab shows alone.

**Add Split View.** Esc in the command bar of the empty pane closes the pane.

**A Peek in a split:**

- The Peek is centred over the whole page area. Only its parent's pane shrinks, is covered and washes out; the other pane stays as it is. The parent pane's focus ring is gone while the Peek shows, and back once it closes.
- Clicking the uncovered part of the other pane closes the Peek, as a click outside a Peek does, and the parent's pane stays focused: the click doesn't focus the other pane.
- Arc shows Close, Expand and Open in Split View on a Peek whose parent is in a split, since it allows more than two panes.

## Peek

Measured in November 2026 from accessibility frames and 60 fps recordings in a 1920×1050 window.

| | Measured |
|---|---|
| Page card | 1723×1030 pt, at x 187 |
| Peek card | 1386×1026 pt (80.4% of the card's width), centred on the card, 2 pt inset at top and bottom |
| Peek shadow | tight and even on every side, no offset: about 15% darker at the card's edge, gone 7.5 pt out (a 4 pt blur at 30% opacity) |
| Parent page | inset 9 pt per side at any window size (measured at 738 and 1678 pt cards on a coloured page), washed out toward the window background (light grey in Light Mode, dark grey in Dark Mode) |
| Buttons | 34.5×33.5 pt circles, 13.5 pt right of the card, top at +7.5 pt, centres 43.5 pt apart: Close, Expand, Split; glyphs 12 pt (×) and 14 pt (expand) across. They ride the card's top-trailing corner as it grows |
| Opening | the parent shrinks and washes out over about 150 ms with an ease-out; the card grows from the link's rectangle, covering two thirds of the way in the first 50 ms and settling by about 170–190 ms (a fitted curve of cubic-bezier(0.3, 1, 0.75, 1) over 190 ms) |
| Closing | the card shrinks toward the link with the same ease-out and is gone in about 85 ms; the parent returns and the wash fades over about 150 ms |
| Confirm pill | red capsule "× Confirm", grows from the × in about 100 ms, holds about 1 s, fades back in about 100 ms |
| Esc | page `preventDefault()` → Confirm; focused text field → Confirm; native `<dialog>` open → Peek closed at once |

[The toolbar](arc-toolbar.md) has the Peek's own toolbar.

## Back, forward, reload and the loading indicator

Measured on 2026-11-07 in Arc on macOS 27.2, with a dark Space theme, in a 960 × 1050 pt window with the sidebar 230 pt wide.

**The history popover**

- **Opening:** a right click on back or forward, with or without Option. Whether a press and hold opens it couldn't be measured.
- **Look:** not an `NSMenu` but a popover. A dark rounded panel (radius about 12 pt, in the Space's theme colour), 220 pt wide, with an arrow at the top whose tip sits about 10 pt below the button, centred on it; the panel's top is about 16 pt below the button. Rows are 204 × 40 pt, from 8 pt inside the panel and stacked with no gap, with 8 pt of padding below the last. Each row has the favicon at 16 pt, 8 pt in, then the title 5 pt after it in white, about 13 pt semibold, one line. The hovered row gets a rounded (about 8 pt) pill of a lighter tint of the theme colour. No separators, no "Show Full History", and no icons for missing favicons seen.
- **Entries:** nearest first; the forward popover centres on the forward button. At most 10 rows, in a scroll view exactly 10 rows tall.
- **Choosing:** a click goes there and closes the popover; Esc closes it. Cmd-click opens the page in a new background tab, which Arc places directly below the current tab, and closes the popover. Option-click behaves like a plain click.

**Reload and stop.** While a page loads, the button shows ✕ (its accessibility label stays "Reload this page"). When the load ends with the pointer on it, it turns back into reload at once: Arc has no hold. Arc shows no stop button for `127.0.0.1`.

**The loading indicator**

- **Where:** a capsule in the 10 pt inset above the card, 4 pt tall, 3 pt below the window's top edge, centred on the card, with the sidebar shown and hidden.
- **Not tied to progress:** it runs on time alone. From navigation start, a 44 pt capsule pulses: it fades in from nothing to white at about 78 % opacity while growing to 48 pt, and back, in nearly straight ramps over about 1.4 s, then stays hidden about 0.2 s (a 1.6 s cycle). After two pulses (about 3 s), if the load is still running, it widens to 128 pt over about 0.35 s and becomes a track (white at about 24 %) with a fill (white at about 80 %) that sweeps: it grows from the left edge to the full width in about 0.33 s, its left edge follows to the right in about 0.33 s, then the track stays empty about 0.4 s (a 1.07 s cycle), until the load ends.
- **End:** when the load finishes or is stopped, the capsule flashes to the full fill, then shrinks towards its centre and fades out in about 0.25–0.4 s.
- **Light Mode:** the same shapes and timing, mirrored: over the light inset (about rgb(238, 233, 247)), the pulse peaks at black about 70 %, the track is black about 22 % and the fill black about 78 %.
- **Not shown:** for a fast load (under about 0.1 s), a load failing at once (connection refused), and same-document navigations (`history.pushState` every 0.5 s). Background tabs weren't measured.

## Deleting a suggestion in the command bar

Measured in Arc 1.170, in Light and Dark Mode.

| | Measured |
|---|---|
| Which rows | Hovered history pages, including the selected row. Not search suggestions from the engine, open tabs or Arc's own rows |
| Button | Drawn about 24.5 × 23 pt, its trailing edge 15 pt inside the row's (its accessibility frame is 26 × 22.5 pt); accessibility label "Close" |
| Glyph | A thin ×, about 9.5 pt square |
| Glyph colour | Grey on a hovered row: (137) on (242) in Light, (193) on (46) in Dark. White on the selected row in both |
| Button hover | A rounded background about 6% black in Light ((160) → (151) on the selected row) and 7% white in Dark ((81) → (97)) |
| Tooltip | "Delete Suggestion" with the keys ⌥ ⌘ ⌫ |
| Clicking | Deletes at once from history, with no confirmation; the command bar stays open |
| ⌥⌘⌫ | Deletes the selected history row. Shift+Delete and Shift+Fn+Delete do nothing special |

## The Site Control Center

Measured in November 2026, from accessibility frames.

| | Measured |
|---|---|
| Pinned tiles | 28 pt tall, 18 pt icon, 8 pt gaps both ways, stretching to share a row 16 pt narrower than the sidebar |
| Columns across | 4 at sidebars of 164–187 pt, 5 from 195 to 340 pt; from somewhere above 340 pt, pinned extensions move into the URL field |
| Tiles per row, 4 across | 2 → 2; 3 → 3; 4 → 4; 5 → 3+2; 6 → 3+3; 7 → 4+3; 8 → 4+4; 9 → 3+3+3; 10 → 4+4+2 |
| Popover | Content 236 pt wide with a 10 pt inset, attached below the button; 262×446 pt in all with Arc's sections and 10 extensions |
| Extensions section | Heading 17 pt tall, 10 pt above the grid; 4 columns of 48×32 pt tiles, 8 pt gaps |
| Pin badge | 14 pt, at +37, +21 from a tile's top-leading corner, so it overhangs 3 pt on each side; solid when pinned, faint on hover otherwise |
| Footer | 32 pt tall, a divider above it, a pill on the left and a 32 pt round "…" button on the right |

- The switch from 4 to 5 across is somewhere between sidebars of 187 and 195 pt, which is a tile minimum between 27.8 and 29.4 pt.
- Arc moves a single pinned extension into its URL field. Where the tiles move depends on how many there are: with two pinned extensions (measured 2026-12-13), Arc shows them as 30 pt buttons in the URL field at 201 pt and wider, and at 190 pt and narrower as a row of 28 pt tiles above the favorites, which then start 36 pt lower.
- The "Settings" section, below Extensions and Boosts, has a row for each setting with a round icon, its name and its state below: Developer Mode ("Off", a hammer), Block Ads & Trackers ("On", a shield), then Automatic Picture-in-Picture ("Allowed", a gear), in that order. An icon is filled with the accent colour while its setting is on, and pale while it's off.
- The "Secure" pill opens the macOS certificate sheet.
- The "…" menu offers Clear Cache, Clear Cookies, Manage Boosts…, New Boost…, Manage Extensions…, Add Extension… and All Site Settings….

## The border around a shared tab

Measured on 2026-12-20 from the owner's screen recording of Arc, 1842 × 2100 px at 2 px per point, 4.9 s, in Light Mode, with the sidebar shown and the page toolbar hidden. The window shows a favorite whose tab Google Meet shares.

**The line.** One solid yellow line all around the page's card, with the card's rounded corners. It reads (254, 198, 2) in the recording, whose colours aren't the screen's: in a recording of Clair made the same way, sRGB (255, 198, 0) reads (255, 191, 1), so Arc's is sRGB (255, 204, 0), macOS's own yellow. Its middle stays at the same place as its width changes, so it's centred on the card's edge: half lies over the page and half over the window's background and the card's shadow.

**The pulse.** Only the width changes; the colour and the opacity don't. At 1.8 s it's thinnest, about 4.3 px, then 5.1, 6.4, 7.4, 8.7 and 9.8 px at 2.0, 2.2, 2.4, 2.6 and 2.8 s, and back: 2 pt to 5 pt at a steady speed, 1 s each way, 2 s in all. The recording's compression spreads the edges, which adds a few tenths of a pixel.

**The dot.** The shared favorite's tile shows the same [recording dot](arc-sidebar-rows.md#the-recording-dot) as a tab that uses the camera or the microphone, in the same corner with the same pulse, 1.5 s, which isn't in step with the border's.

**What isn't there.** No bar over the page. The URL field's trailing end, the part of it in the recording, shows no screen-sharing icon.

Not observed: a split, a Peek, page full screen, Reduce Motion, and the tab that shares.
