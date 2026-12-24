# Arc: Spaces and profiles

Observed on 2026-11-11 in Arc, in a 960×976 pt window on a 1920×1080 display. It ran in a virtual machine, so timings are approximate. Frames are in screen points; the window's origin was (0, 30). It adds to [the window](arc-window.md).

## Storage

- A Space stores its profile as Chromium's profile directory name: `{"default": true}` or `{"custom": {"directoryBasename": "Profile 1"}}`.
- A profile's name lives only in Chromium's `Local State` (`profile.info_cache`).
- A Space's icon is `customInfo.iconType`, such as `{"icon": "planet"}`; a Space without one stores nothing.
- Favorites are stored per profile.

## Sidebar

| Element | Observed |
|---|---|
| Space header | Icon 26×26 at x 13, name from x 41 (from x 13 without an icon), 18 pt high, at y 234. A "More" button appears at the trailing edge on hover. |
| Footer switcher | One 36×34 item per Space, centred in a 144×50 strip between the leading button and the plus. An item is the Space's icon, or a dot when it has none; the current Space's is darker. The switcher is absent with one Space. |
| Plus menu | A 222×308 popover above the plus, items 194×40: New Space, New Folder, New Easel, New Boost, New Split, New Tab ⌘T. The plus becomes a × while it is open. |

## Switching Spaces

- Clicking a footer item slides everything between the URL field and the footer sideways, like pages. The top row, URL field, footer and page card stay put.
- A Space to the left comes in from the left.
- About 300 ms in all in the virtual machine: roughly 80% of the distance in the first 100 ms, then it settles. On real hardware Arc is about 90% there in its first moved frame and settled by about 100 ms.

## New Space

- The sidebar pages sideways to an inline form; the page card empties.
- Illustration, "Create a Space", "Separate your tabs for life, work, projects, and more."
- Name field (placeholder "Space name…", focused) with an icon button at its leading end, at y 275.
- "Profile" row, 200×36 at (14, 309), with a popup showing the profile's name and an (i).
- "Choose a Theme" row, 200×36 at (14, 353).
- "Create Space", 200×36 at (14, 874), accent-filled and disabled until a name is typed; "Cancel" below it.
- The footer shows the existing Spaces plus a dot for the new one, and hides its two buttons.
- The profile popup is a native menu: each profile with a checkmark on the chosen one, a separator, "New Profile…".
- After Create Space the window shows the new, empty Space.

## Icon picker

- A popover from the icon, with a segmented control: Emoji and Icon.
- Emoji: a search field, a 7-column grid and a category bar.
- Icon: a fixed 8×7 grid of 56 glyphs, including star, bookmark, heart, flag, bolt, bell, lightbulb, folder, calendar, envelope, book, people, terminal, tools, moon, sun, planet, leaf, cloud, paw, basket, gift, bed, fork and knife, dumbbell, plane, music note, palette, video, code, map, flame, skull, thumbs up and tram.
- From the Space header's menu, the header shows a dashed square where the icon goes while the picker is open.

## Space header menu

Change Space Icon… · Rename Space… · Edit Theme Color… · Set Profile › · — · New Folder · Live Folders › · — · Share Space… · Export "…" into Folder › · — · Manage Spaces… · — · Delete Space

- **Rename Space…** turns the name into an inline field with its text selected; "Done" replaces the More button.
- **Set Profile ›** lists the profiles with a checkmark on the Space's, a separator, then "New Profile…".
  - On a Space with no tabs it applies at once.
  - On a Space with tabs it asks first: "Switch to your **Work** Profile?", "Each Profile has different browser data, so your **Temp** Space might look a little different! For example, you might get logged out of some websites, see different Favorites up top, or need to re-install an extension. This action cannot be undone.", Cancel (Esc) and "Switch it up" (Return). The tabs then reload in the new profile, in the same order.
- **Delete Space**
  - On a Space with no tabs it deletes at once, moves the window to the neighbouring Space and shows the toast "Space deleted! Use ⌘Z to undo."
  - On a Space with tabs it asks first: "Delete your "Temp" Space?", "This will archive all the tabs and folders inside it.", Cancel (Esc) and Delete (Return).

## Profile sheets

Each is a sheet centred on its window, with Cancel (Esc) and a default button (Return).

| Sheet | Text |
|---|---|
| New profile (450×426) | "Create a new Profile", "Profiles make your Spaces truly separate — with their own history, saved passwords, extensions, and other browsing data. No more flipping between work and personal accounts!", "What do you want to call this Profile?", a field (placeholder "Personal"), "Profiles are **not synced** between computers.", "Create Profile" (disabled until a name is typed) |
| Rename (496×255) | "Rename your Profile", "This won't affect the names of any of the Spaces associated with this Profile.", a field holding the name, selected, "Save" |
| Delete | "Delete this Profile", "Deleting **Work** will permanently remove any cookies, history, preferences, and logins that belong to this Profile. To continue, please type the name of this Profile:", a field (placeholder: the name), "Delete" (disabled until the name is typed) |

## Settings › Profiles

The window is 701×650 on this pane.

- Help text across the top: "Profiles help keep your data separate across Spaces — like history, logins, cookies, and extensions. You can use any Profile across one or more Spaces." and a "Learn more." link.
- Left card, 205 wide: the header "Your Profiles", then one 40 pt row per profile with its name and, at the trailing end, "1 Space" or "2 Spaces" (nothing for a profile with none). Below the list: Add (+), Remove (−) and Rename buttons.
- Remove is enabled only for a profile with no Spaces.
- Right, for the selected profile: a card with Search engine (popup), Manage search ("Search Settings…") and Include search engine suggestions (switch); a card with Archive tabs after, New documents and Download location (popup showing the folder); then "Your Data and Settings" and a card of rows, each with a coloured icon and a trailing arrow: Privacy and Security, Passwords, Credit Cards, Notifications, Clear Browsing Data.

## Tabs across windows

- Every window lists the same tabs for a Space.
- A new window shows the same Space with no tab selected.
- Selecting, in window B, the tab window A shows moves the live page to B. A keeps the row selected and shows a dimmed still of the page, taken at that moment; its URL field empties and its back, forward and reload buttons disable.
- Focusing A, by a click anywhere in it, moves the live page back to A and leaves the still in B.
- Closing a tab that another window is dimmed on leaves that window with no tab selected.

## Which tab becomes active after a close

In order:

1. The tab the user selected the closed tab from, if it still exists.
2. Otherwise the row above.
3. Otherwise the row below.

It remembers one step: after a close lands on a tab, the next close uses the row above. A tab that another window is showing isn't skipped; it is taken, and that window dims.

## The Space switcher at each width

Nine screen recordings of Arc, made by the owner on 2026-12-19 and measured frame by frame; they aren't kept. Sizes are in points. Arc had seven Spaces: the first and the last without an icon, the others with an emoji. The owner's Arc switches Spaces with ⌘1 to ⌘9.

| Recording | What it shows |
|---|---|
| `hover tooltip` | the tooltip over three items of a compact strip |
| `resize breakpoints` | the sidebar narrowed from 366 to 164 pt |
| `width 1 hover` | the pointer over the strip at about 165 pt |
| `width 1 keyboard switch` | Spaces switched from the keyboard at about 211 pt |
| `width 2 hover`, `width 2 hover 2` | the pointer over a compact strip at about 224 and 207 pt, showing the first and the fourth Space |
| `width 2 keyboard switch` | Spaces switched from the keyboard at about 274 pt |
| `width 3 hover`, `width 4 hover` | the pointer over a whole strip at about 268 and 327 pt |

Widths marked "about" are estimates: those recordings are cropped to the footer.

### The strip and the sidebar's width

- The strip's room is about the sidebar's width less 83 pt, between the two buttons, which keep their places at every width.
- Whole strip: each item has min(34, room ÷ Spaces) pt, and the items touch. At 34 pt the strip is centred between the buttons. Measured pitch: 34 pt from 366 down to 321 pt, 31.5 at 304, 28.5 at 282, 27 at 274, 26.5 at about 268, 23 at 246, 22 at 238.
- The strip is whole at 237 pt, with items of exactly 22 pt, and compact at 236. The change takes one frame, with no animation. The recording only narrows the sidebar; widening it is the same in reverse, as the owner confirms.
- Compact strip: one wide item of 22.5 pt, and the others share the rest evenly: 20.5 pt each at about 224 pt, 17 at about 207, 9.5 at about 165. All seven Spaces fit at 164 pt, with no clipping and no scrolling. The strip's width doesn't change with which item is the wide one.
- Icons are 15 to 16 pt, the large dot 8 pt and the small dot 4 pt, at every width.
- The current Space's icon has its full colour; the others are grey and dimmed. On a footer of rgb(182, 176, 193), the current Space's dot is rgb(83, 81, 86) and another's rgb(133, 127, 138).

### Under the pointer

Whole strip:

- A rounded fill covers the item, as wide as the item (34 pt at 327 pt, 26.5 at 268) and 32 pt high, with a corner radius of 6 to 7 pt, about 8% black.
- The icon under the pointer takes its full colour; a dot darkens, from rgb(133, 127, 138) to about rgb(105, …).
- Nothing moves or changes size. The current Space's item doesn't change.
- The fill fades in over 150 to 200 ms and out over 120 to 150 ms; the icon takes its colour over about 200 ms, slowing.

Compact strip:

- No fill.
- The item under the pointer takes the wide slot: an icon appears at full size and colour, fading in over the dot in 200 to 250 ms; a Space without an icon shows the large dark dot, growing from the small one.
- The current Space's item gives the wide slot up and becomes a small dot at the same time; an icon scales down to the dot while it fades, in about 150 ms.
- The items between the two slide as the slots change, in 150 to 200 ms, slowing. The others stay.
- Over the current Space's item, the strip is as it is at rest. When the pointer leaves the strip, it goes back to rest the same way.

### The tooltip

- One line in a capsule about 28 pt high, with a soft shadow and no arrow: the Space's name, a chip with a round profile icon and the profile's name, and two key caps, ⌘ and the number.
- About 11 pt before the name, 7.5 between the name and the chip, 6 between the chip and the keys, 3 between the keys, 10 after them. The chip is about 22 pt high.
- It sits above the strip: its bottom edge about 16 pt above the top of the large dot, 20 pt above the strip's middle. It is centred over the item under the pointer where there is room, and moved sideways to stay on the screen, as the owner says. In the recording the window was at the screen's leading edge and every tooltip was wider than the room before its item's middle, so each started about 8 pt from the edge.
- It appears, in one frame, 400 to 600 ms after the pointer last moved. From one item to the next its content changes in one frame, without hiding. When the pointer leaves, it fades out over about 250 ms.

### Switching Spaces from the keyboard

Whole strip (about 274 pt): nothing moves. The old Space's icon fades to grey as the new one's takes its colour, together, in 180 to 200 ms, slowing; a dot keeps its 8 pt and only changes colour.

Compact strip (about 211 pt):

- The new Space's icon appears at once, at full size and colour.
- The old Space's icon becomes a grey dot of about 7.5 pt, which shrinks to 4 pt in 150 to 180 ms.
- A Space without an icon that becomes current has its dot grow from 4 to 8 pt and darken, in about 150 ms.
- The items between slide about 4 pt as the slots change.

### More Spaces than fit

Not recorded: the owner's description. With more Spaces than the sidebar has room for, the strip is clipped and scrolls sideways, with no scroller showing.

### What the recordings leave open

- **The tooltip's delay.** Bounded, not measured: 400 to 600 ms after the pointer last moved in `hover tooltip`, where the pointer was on the item as the recording began, and between 330 and 720 ms after the pointer arrived in `width 1 hover`, which has no frames in between.
- **The easing.** Every animation is fastest at its start and slows; the colour's fade was sampled frame by frame (0.13, 0.30, 0.46, 0.61, 0.73, 0.81, 0.87, 0.93, 0.97, 1 of the way). No curve was fitted to it.
- **Another number of Spaces.** Every recording has seven, so that the strip turns compact at 22 pt an item, and not at a sidebar of 237 pt, is inferred.
- **The tooltip near the trailing edge of the screen.**

## The plus menu

Measured from two screen recordings the author made of Arc on 2026-12-20, one in Light and one in Dark Mode, at 60 frames a second, of a sidebar 226 pt wide. What the recordings can't show, the author tried by hand ("What the author found in Arc"). [The first measurement](#sidebar), in a virtual machine, read 222×308 with rows of 194×40.

| Picture | Shows |
|---|---|
| [plus-menu-light.jpg](pictures/plus-menu-light.jpg) | The popover open in Light Mode: six rows in three groups, New Tab highlighted, the arrow over the button, and the button showing a ×. |
| [plus-menu-dark.jpg](pictures/plus-menu-dark.jpg) | The same in Dark Mode. |
| [plus-menu-narrow-light.jpg](pictures/plus-menu-narrow-light.jpg) | The author's screenshot of the popover in a sidebar narrower than it: it starts just inside the window and reaches over the page. |

### Measurements

In points.

| What | Value |
|---|---|
| The popover's width | 210 |
| Its trailing edge | the plus button's trailing edge |
| Its body's bottom to the button's top | 16 |
| The arrow | about 10 wide and 5 tall, its tip about 3 before the button's centre, 19 from the popover's trailing edge |
| The corners | about 12 |
| Above the first row and below the last | 8 |
| A row | 40 tall |
| Between two groups | 17: 8, a line of 1, and 8 |
| The line | from 12 after the popover's leading edge to 12 before its trailing edge |
| The highlight | the row's height, from 8 after the popover's leading edge to 8 before its trailing edge, with corners of about 8 |
| The icon | about 19 wide, its leading edge 18 from the popover's, centred in the row |
| The title | 13 pt semibold, its leading edge 50 from the popover's |
| The shortcut | 13 pt, its trailing edge 20 from the popover's |
| Six rows in three groups | 290 tall |

### Colours

Arc tints them with the Space's colour, here a violet blue.

| What | Light | Dark |
|---|---|---|
| The surface, opaque | `#FBFBFD` | `#010420` |
| The highlight | `#CBCDFF` | `#282C84` |
| The line | `#CBCCFC` | `#2C2982` |
| The title and the icon | black | white |
| The shortcut | a light tint, about `#B0B3F5` | a grey, about `#5E626D` |
| The button's glyph | `#46414B` | `#97919E` |

### Motion

Counted in frames of 1/60 s.

- **Opening.** The popover shows over about 3 frames: it fades in, and its first frame is a little smaller and lower, growing from the arrow. New Tab's highlight shows from the fourth frame. The plus starts turning about 6 frames after the popover's first, and is a × 3 or 4 frames later, a turn of 45°.
- **While open.** The button's hover fill fades out, though the pointer is still on it.
- **Closing.** The popover fades over about 3 frames, shrinking a little towards the arrow. The × starts turning back 3 or 4 frames after the fade starts and is a plus 2 or 3 frames later, as the hover fill comes back.

### What the author found in Arc

The recordings couldn't show these. The author tried them in Arc on 2026-12-20.

- **It opens as the button is pressed.** Holding the press, moving onto a row and releasing there chooses it, in one press and release.
- **The highlight leaves** when the pointer leaves a row.
- **A click outside only closes the popover.** A click on a tab's row doesn't show the tab.
- **In a sidebar narrower than the popover** (a sidebar of 181 pt): the popover keeps its 210 pt, starts 6 pt inside the window's leading edge and reaches 35 pt over the page. The arrow's tip is at the button's centre. No row is highlighted there, the pointer having left the rows.
- **The keys.** As the popover opens, with the pointer not yet over it, New Tab is highlighted, and Up, Down and Return move the highlight and choose. Once the pointer has been over the rows and left, so that no row is highlighted, Up, Down and Return do nothing.
- **A held press released away from the rows** closes the popover, and so does one released on the plus button without having moved off it. A quick click leaves it open: the button behaves as a system pull-down menu's does.
