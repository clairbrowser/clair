# Arc: the sidebar's rows and tiles

Pinned tabs, favorites, a row's fills and buttons, the recording dot, and several rows selected together. Sizes are in points. [The window](arc-window.md) has the first measurements of a row.

## Pinned tabs and favorites

Observed in Arc 1.17x on 2026-11-14, with a 228 pt sidebar.

**Geometry**

| Element | Measurement |
|---|---|
| Rows | 40 tall on a 41 pitch; favicon 18×18 at x=17; title from x=43; hover button 26×26 at x=189 |
| Second line ("Back to Pinned URL", "Double-click to rename") | 16 tall, at the title's y+17 |
| Space header to first pinned row | 3 |
| Divider | a 17-tall row with a 0.5 hairline from x=18 to 210, shortened while "↓ Clear" shows |
| Clear | a 12×9 arrow plus text, at the trailing end of the divider |
| Navigated pinned tab | the favicon becomes a 38×38 button at x=7; the title moves to x=45 after a grey "/" |
| Rename field | x=41, 19 tall: 170 wide from Rename…, 144 from a double-click because the × stays |
| Favorites grid | below the URL field; 8 inset and 8 gaps; tiles 47 tall; height 63, 118 or 173 for 1, 2 or 3 rows |
| Favorites columns | rows = ceil(n/4), columns = ceil(n/rows): tiles 212, 102, 65.3 or 47 wide (47 is square) |
| Empty favorites box | dashed accent border on a light accent tint, 105.5 tall: a star in an accent circle, "Drag to add Favorites" in bold, "Favorites keep your most used sites and apps close", and a dismiss × at the top-trailing corner. The owner reports that Arc never shows it again once it's dismissed or a favorite has been added |

**Colours, against Arc's default Space theme (RGB)**

| Surface | Light | Dark |
|---|---|---|
| Sidebar background | 232 229 248 | 41 41 61 |
| Active pill | 245 244 246 | about 88 86 101 |
| Hover pill | 221 218 236 | 62 62 80 |
| Hovered × or − | 207 203 219 | 78 78 95 |
| Favorite tile, idle | 216 216 238 | 63 62 82 |
| Favorite tile, hover | 206 205 227 | 73 72 92 |
| Favorite tile, selected | 245 245 249, with a 2 pt ring in the favicon's main colour | about 149 149 157, with the same ring; see below |
| Divider hairline | 198 195 210 | 79 73 90 |

**The selected tile in Dark Mode** is translucent and leans toward its icon's main colour. On a sidebar of about 28 28 28, a grey icon's tile is 144 144 144, YouTube's 154 130 131 and Gmail's 148 130 134: white at 51 % for the first, and white mixed 18 % with the icon's colour, at 56 %, for the others.

**Behaviours**

- **Pinning:** Cmd+D pins at the bottom of the pinned list with about a 100 ms slide, and unpins to the top of Today.
- **Hover button:** − ("Close and Keep Pinned ⌘W") on the selected pinned tab; × ("Archive this tab", which removes the pin) on any other. Cmd+Shift+T brought a removed pin back in place.
- **Closed pinned tabs** look exactly like open ones, with the favicon from the last load.
- **Collapse:** the chevron turns from ˅ to ›, the rows clip away in about 130 ms, and the active pinned tab stays visible.
- **Rename:**
  - The field is in place, borderless, on the row's pill. Double-click puts the caret where it clicked; Rename… selects all.
  - Return keeps, Esc cancels, and an empty name restores the title. The placeholder is the page title.
  - The name survives navigation and unpinning.
  - The tooltip shows the name alone; an unrenamed tab's shows the title plus "Double-click to rename".
  - The window title is the name.
  - Favorites rename in a 450×222 sheet: "Rename Tab…", placeholder "Keep it short and sweet!", Cancel ESC and Rename ↩.
- **Edit Pinned URL sheet:** a large favicon, "Edit Pinned URL", "This is what opens first when you click this tab or its favicon.", a URL field with its text selected and the placeholder "Enter a URL…", and Cancel and Save.
- **Storage:** the custom name is the item's top-level `title`; `savedURL` and `savedTitle` stay at the pinned page while the tab is navigated away; favorites live in one `topApps` container per profile; order is `childrenIds`.

## The favorites grid at each width

Measured on 2026-12-13, with the sidebar dragged from 164 to 500 points, in Spaces whose profiles have three, four and five favorites (the owner added the fifth during the run). Frames come from Arc's accessibility tree: the tiles are the buttons in `sidebarFavoritesCollectionView`.

| Sidebar | Five favorites | Four favorites | Three favorites |
|---|---|---|---|
| 500 | three and two, 156 wide | | |
| 499 | | one row, 114.8 wide | |
| 400 | | one row, 90 wide | |
| 300 | | one row, 65 wide | |
| 260 | | one row, 55 wide | 75.7 wide (259) |
| 240 | | one row, 50 wide | |
| 232 | | one row, 48 wide | |
| 228 | three and two, 65.3 wide | one row, 47 wide, square | |
| 220 | | two rows of two, 98 wide | |
| 210 | | two rows of two, 93 wide | |
| 201 | | two rows of two, 88.5 wide | one row, 56.3 wide |
| 190 | | two rows of two, 83 wide | one row, 52.7 wide |
| 180 | three and two, 49.3 wide | two rows of two, 78 wide | one row, 49.3 wide |
| 174 | | | one row, 47.3 wide |
| 172 | two, two and one, 74 wide | | |
| 164 | two, two and one, 70 wide | two rows of two, 70 wide | a row of two and a row of one, 70 wide |

- Tiles are 47 points tall at every width, 8 points from the sidebar's edges and from each other, rows 8 points apart. A shorter last row stays at the leading edge, its tiles as wide as the others.
- Every width fits one rule: at most four across, and fewer if a tile would be under 47 points wide, then as few rows as that allows and as few columns as those rows allow. Four square tiles need 228 points, three need 173, two need 118, so at the least width, 164 points, a row holds two.
- The cap of four holds in wide sidebars: at 500 points, where eight square tiles would fit, five favorites show as three and two.
- Arc's divider doesn't settle at every width: drags to 225 and 227 points ended at 228, to 229 at 232, and to 176 at 180.
- With pinned extensions, the favorites start lower: see [the Site Control Center](arc-page.md#the-site-control-center).

## A favorite's Peek badge

Measured in [peek.jpg](pictures/peek.jpg), at one pixel a point, in Light Mode on the selected favorite. While the favorite has a Peek open, the Peek page's favicon lies over the tile's top-trailing corner on a tile of its own:

- **The badge:** opaque white, 20 × 20 pt with corners of about 5 pt. Its centre is 5 pt in from the favorite's trailing edge and 6 pt down from its top, so it overhangs both.
- **The favicon:** 16 pt, in the middle.
- **Its shadow:** black at about 26%, a 3 pt radius, 1 pt down.

Not observed: the badge in Dark Mode, or on a favorite that isn't selected.

## The favorites' drop zone

From the owner's recordings of 2026-11-23, in Light Mode, of a sidebar about 229 pt wide whose profile had no favorites and whose "Drag to add Favorites" box had been dismissed. Measurements are accurate to about ±1 pt. Dark Mode wasn't recorded.

- **Appearing.** With a Today tab dragged up over the Space header, which shows its drop highlight, the box appears in one frame, with no animation, once the pointer goes above the header, pushing the Space down by its height. Before that, the pointer over the top row shows "+".
- **While the drag is elsewhere:** the dismissable box's layout (94 pt tall, inset 8 pt, a star in an accent circle, "Drag to add Favorites" in bold, the message in grey), with no ×. The dashed border is fainter (172 against a 228 background, about 30 % accent), and the fill only slightly lighter than the sidebar (231 against 227, about 12 % white), not accent-tinted.
- **The drag over the box.** The border turns solid, in the same colour, the fill lighter (235, about 30 % white), and the star, title and message fade to about half. The drag shows a square tile, about 45 pt, with the tab's icon.
- **Leaving.** The box stays while the drag is anywhere else, and goes in one frame when the drag ends.
- **A drop on the box:** the box goes at once, the drag image settles where the tile goes, and the tile appears, filling the row.

## Row fills

Measured on 2026-12-20 in Arc 1.174.1, with a row under the pointer beside two selected rows (RGB):

| | Plain | Under the pointer | Selected | Active |
|---|---|---|---|---|
| Light Mode | 228 223 238 | 215 211 228 | 203 200 214 | 245 245 246 |
| Dark Mode | 19 14 32 | 17 13 32 | 16 13 30 | 219 218 221 |

In Light Mode the selected fill is about twice as dark as the hover's: 11% against 6%. A selected row under the pointer keeps the selected fill. In Dark Mode, in that Space's theme, both barely show.

## Pinned rows under the pointer

The owner's screenshots of Arc, sent on 2026-12-18, in Light Mode, of a sidebar about 178 pt wide (a 162 pt pill). The tab was a Google Meet call. They are at about 2 px per point, cropped by hand, so a measurement is good to a point or so.

| Picture | Shows |
|---|---|
| [pinned-split-dot.png](pictures/pinned-split-dot.png) | A selected pinned split whose leading page records, the pointer away: the dot in the leading chip, left of its favicon, and "u…" for its title. |
| [pinned-split-hover-dot.png](pictures/pinned-split-hover-dot.png) | A selected pinned split whose trailing page records, under the pointer: the leading chip as wide as before, the trailing chip narrowed to its dot and favicon, and the − after it. |

### With a recording dot

**A pinned tab away from its URL.** The dot's leading edge is 9 pt into the pill, where the favicon's frame starts without it, and the favicon's frame 14 pt further in, as on a Today row. The "/" is centred 5 pt after the favicon's frame and the title follows it, as without the dot: the whole row after the dot moves 14 pt.

**A pinned split at rest.** The chips are equal, about 76 pt each. The dot is 5 pt into its chip and the favicon's frame 6 pt after it, as in [a Today split](#the-recording-dot).

**A pinned split under the pointer.** The leading chip keeps its place and its width, about 76 pt. The trailing chip keeps its leading edge and narrows from about 74 pt to about 45 pt, by about 29 pt: the button and the gap before it. Its dot and favicon keep their places in the chip. 45 pt is the dot's 5 pt inset, the 8 pt dot, 6 pt, the 18 pt favicon frame and 6 pt, with about 2 pt over: the chip shows no title and no ellipsis. The − is centred about 15 pt from the pill's trailing edge.

**A named split.** No dot while a page of it records.

### A pinned tab away from its pinned URL, under the pointer

Frames of the owner's recording of Arc, sent on 2026-12-18 (346 × 106 px at 2 px per point, Light Mode): a pinned tab on "Cat", away from its pinned Wikipedia page, first while another tab shows, then selected. The pill is 36 pt high and starts 8 pt into the frame.

| Picture | Shows |
|---|---|
| [pinned-away-rest.png](pictures/pinned-away-rest.png) | Not selected, the pointer away: the favicon, the "/" and the title. |
| [pinned-away-row-hover.png](pictures/pinned-away-row-hover.png) | The pointer on the title: a fill from after the favicon to the row's end, the row's button, and no "/". The favicon is outside the fill. |
| [pinned-away-back-hover.png](pictures/pinned-away-back-hover.png) | The pointer on the favicon: a rounded square behind it at the row's leading end, the title moved up over "Back to Pinned URL", and neither the fill after the icon nor the row's button. |
| [pinned-away-selected-hover.png](pictures/pinned-away-selected-hover.png) | Selected, the pointer on the title: the white pill, the "/" and the −. |
| [pinned-away-selected-back-hover.png](pictures/pinned-away-selected-back-hover.png) | Selected, the pointer on the favicon: the pill's leading end tinted, up to a straight edge after the favicon, the title over "Back to Pinned URL", and no −. |

**The fill after the icon.** It starts 30.5 pt into the pill, 3.5 pt after the favicon's 18 pt frame, and ends with the pill, at the pill's height, its corners rounded like the pill's. Its colour is the hovered row's.

**Back to Pinned URL.** The pill's leading 36 pt, as high as the pill: the favicon's frame is centred in it. On a row that isn't selected it is a rounded square in the hovered row's colour. On the selected row it is the pill's own end, sRGB (231, 232, 238) on the pill's (242, 244, 247), about 4.5% darker, with the pill's rounding at the leading edge and a straight edge at 36 pt.

**The "/".** About 2 pt across at its middle and at about 30% of the text's colour: heavier than a regular-weight "/". It is centred 5 pt after the favicon's frame, and the title starts 10 pt after the frame, as measured before.

**The title and its line.** The title's cap top is 13.5 pt below the pill's top at rest and 6.5 pt under Back to Pinned URL, with "Back to Pinned URL" under it.

**The motion.** Coming onto the favicon, the title moves up over five frames at 60 fps (2, 4, 3, 3 and 2 px), while "Back to Pinned URL" fades in; leaving, it moves back over four or five. The fill changes in one frame.

**Back to Pinned URL's fill** (the owner's screenshots, 2026-12-18), against what is behind it:

| | Not selected | Selected |
|---|---|---|
| Light, hover | 4.9% black | 4.5% black |
| Light, mouse down | 6.8% black | 6.2% black |
| Dark, hover | 10.3% white | 9.6% white |
| Dark, mouse down | 6.5% white | 6.4% white |

The button doesn't change size and the favicon doesn't move. With Cmd held, the line reads "Separate From Pinned Tab".

**The "/", again.** On the selected pill: 15 pt high, 2 pt across its stroke on every row, 30.5% darker than the pill, centred on the pill's height, leaning 3.5 pt over its height.

**The × and the −.** On a hovered Today tab ([tab-hover-close.png](pictures/tab-hover-close.png)): the × is 10 pt across and high, its strokes 2.5 pt across, centred 18.25 pt from the pill's end, and the title could run to 7 pt before it. The − in the recording is 13 pt across and 2 pt thick.

**× into −, and back** (the owner's recording, sent on 2026-12-24, 442 × 82 px at 2 px per point and about 60 fps, Light Mode). The two strokes of the × keep their length and turn about its middle, from 45° to flat, and back when − closes the page under the pointer. Nothing fades. They lie flat after about 0.1 s, swing some 6° past, and rest after about 0.3 s: a spring with a response of 0.29 s and a damping ratio of 0.57 fits both ways to within about 1°. The row's fill changes in one frame, as the swing starts.

**The row's button.** Under the pointer the row that isn't selected shows −, though Arc 1.177.0 showed × there on 2026-12-15.

Not observed: Dark Mode, a pinned split that isn't selected under the pointer (its ×), and how much room Arc's chip needs before it shows a title.

## The recording dot

Seen on 2026-12-12 in Arc 1.174.1, in Light Mode, in a 960 × 1050 pt window with a 201 pt sidebar, with a 6 s recording at 60 fps. The tab was a Google Meet call using the camera and the microphone.

| Picture | Shows |
|---|---|
| [recording-dot-split-row.png](pictures/recording-dot-split-row.png) | The owner's screenshot of a selected split's row whose trailing page records: the dot in that page's chip, left of its favicon. The leading chip has none. |

### Measurements

**The dot.** 8 pt across: a white disc with a 6 pt red core, so a 1 pt white ring. On the tile's lossless screenshot the red is sRGB (255, 27, 26) and the ring (255, 255, 255).

**On a row.** The accessibility tree gives the favicon's 18 pt frame at x = 17 pt on a row without the dot and at x = 31 pt on the row with it, and the title at 43 pt and 57 pt: both move 14 pt. The dot spans x = 17 to 25 pt, so its leading edge is where the favicon's frame was, with 6 pt from the dot to the frame. It is centred on the row's height. The speaker's button keeps its place after the favicon.

**In a split's chip.** From the owner's screenshot ([recording-dot-split-row.png](pictures/recording-dot-split-row.png)): the dot's leading edge is 5 pt into the chip, where the other chip's favicon frame starts 6 pt in, and the recording page's favicon frame starts about 19 pt in, so 6 pt after the dot and about 13 pt further in than without it. The dot is centred on the chip's height.

**On a favorite's tile.** The dot's centre is 10 pt from the tile's trailing edge and 10 pt from its bottom edge, measured from the outer edge of the selected tile's ring.

**The pulse.** Only the red core fades, over the white disc. Its opacity goes from 1 to about 0.36 and back in 1.5 s: 0.75 s each way, slow at both ends (ease in, ease out), without a pause at either end. The ring's pixels stay the same through the recording. Nothing moves or changes size.

| Time (ms) | 500 | 650 | 800 | 950 | 1100 | 1250 | 1400 | 1550 | 1700 | 1850 | 2000 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Green channel at the dot's centre | 2 | 24 | 73 | 118 | 155 | 161 | 148 | 115 | 68 | 21 | 1 |

**A favorited split's tile.** It shows no dot while one of its pages records (confirmed in Arc by the owner, 2026-12-12).

**What shows it.** The camera, the microphone or both: the dot's tooltip in Arc names both (confirmed by the owner, 2026-12-12).

**Appearing.** The owner confirmed that the favicon and title don't slide when the dot comes or goes.

Not observed: Dark Mode, a pinned tab's row, a Peek that records, and whether several dots pulse together.

## Selecting several rows

Seen on 2026-12-20 in Arc 1.174.1, in Light Mode, in a Space with tabs titled "Tab A" to "Tab M", with real clicks and drags.

| Picture | Shows |
|---|---|
| [selection.jpg](pictures/selection.jpg) | "Tab A" active, with its white pill; "Tab B" and "Tab C" Cmd+clicked, with a grey fill. |
| — | The button held down on "Tab B", selected but not active: "Tab A" is still active and the selection is as it was. On release "Tab B" became active, alone. |
| [selection-drag.jpg](pictures/selection-drag.jpg) | A, C and E dragged by C's row: one pill with the active tab's title, a second pill's edge under it, and a red count, 3, at its top-leading corner. The rows stay in place, and the insertion line shows between F and G. |
| — | The same kind of drag over the Space header: the accent band covers it. |
| — | C, A and E, in that order in the list, dropped above the divider: pinned in that order. |
| — | That selection dragged below the last Today tab: no insertion line. Dropped there, nothing moved. |

### Selecting

- **Cmd+click** adds a row to the selection, or takes it out. The active tab stays active.
- **The active tab** counts as selected: with two rows Cmd+clicked, the menu says "Share 3 Items…" and a drag counts 3.
- **Shift+click** selects from an anchor to the row clicked. The anchor is the active tab's row at first, and then the row last added with Cmd+click. A second Shift+click replaces the first one's range, and rows picked with Cmd stay.
- **Cmd+click on the active tab's row,** as the author reports it, not probed here: with one other row selected, the active tab leaves the selection and the other row's tab becomes active; with more than one other selected, nothing happens.
- **Favorites** can't be selected with others, as the author reports it, not probed here.
- **A folder** can be Cmd+clicked into a selection with pinned tabs and Today tabs.
- **A selected row** has a grey fill, darker than the hover's ([Row fills](#row-fills)).
- **A press on a selected row that isn't active** does nothing while the button is down. On release, the row's tab is active and nothing else is selected.
- **A press on a row outside the selection** makes its tab active on the press, and nothing else is selected.
- **A click on the sidebar's empty space** clears the selection. Esc doesn't.
- **Cmd+click on "New Tab"** opens the command bar, as a click does.

### Dragging

- **A press on a row outside the selection, dragged,** drags that row alone.
- **Dropped among Today tabs,** the selection lands together, in the reverse of its order in the list: A, C, E became E, C, A, and D, F, E, picked in the order D, E, F, became E, F, D.
- **Dropped in the pinned section,** above the divider of a Space with no pinned tabs, the tabs were pinned in the list's order.
- **A selection with a folder in it** dropped below the last Today tab moved nothing, not even its tabs.
- **After a drop** nothing is selected but the active tab.

### Menus

A right click on a selected row opens the selection's menu. A right click on a row outside the selection opens that row's own menu.

| Selection | Items |
|---|---|
| Today tabs | Copy Links, Share N Items… / Change Icon… and Mute, both disabled / Open in Split View, Duplicate, Move to ›, New Folder with N Items / Archive Tabs, Archive Tabs Below (disabled) |
| Pinned tabs | The same, ending with Remove Pins in place of the two Archive items |
| With a folder | Copy Links, Share N Items… / Open in Split View (disabled), Move to ›, New Folder with N Items / Delete |

- **Open in Split View** was enabled with four Today tabs selected too. It wasn't chosen.
- **Move to ›** lists every Space, with a tick on the one shown.
- **New Folder with 2 Items,** on two Today tabs, made an open folder "Untitled" at the end of the pinned section, its name selected for editing, with the two tabs in it in the list's order. Nothing was selected afterwards but the active tab.

### Closing

- **Cmd+W** with two rows selected closed both.
- **The × of a selected row** under the pointer closed that tab alone. The others stayed selected.

### Not observed

- **A middle click on a selected row.** The author's middle button is taken by macOS.
- **Archive Tabs, Remove Pins, Delete, Duplicate and Open in Split View** on a selection.
- **A drop on the favorites, on the page, or on a tab's row to make a split.**
- **A selection as the active tab changes from the keyboard,** or the Space does.
