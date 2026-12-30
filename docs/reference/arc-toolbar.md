# Arc: the page toolbar

Seen on 2026-11-15 in Arc 1.173.1 (90936) on macOS 27.2.1, with View › Show Toolbar (⇧⌘D) on, in Light Mode, in a 959 × 976 pt window with a 228 pt sidebar. Measurements are in points; glyph centres are accurate to about ±1 pt. The split view's pane headers, which are this toolbar whatever the setting, are in [the page area](arc-page.md#split-view) and [the window](arc-window.md#split-view): a focused pane's header is this toolbar plus a close button (×), and an inactive pane's keeps back, forward, the host and ×.

| Picture | Shows |
|---|---|
| — | The default for contrast: back, forward and reload in the sidebar's top row, and the URL field below it. |
| [toolbar-on.jpg](pictures/toolbar-on.jpg) | Toolbar on, sidebar shown, on example.com. The sidebar keeps only the window controls and its toggle. The URL field is gone, so favorites move up into its place. |
| — | The same on Hacker News. The toolbar keeps its own grey rather than taking the page's white or orange header colour. |
| — | Toolbar on, sidebar hidden (Cmd+S): the sidebar toggle joins the toolbar at its leading edge, and no window controls show. |
| — | Right-clicking the host: Copy URL, Share ›, Capture…, Capture Full Page, —, Manage Extensions…, —, Show Full URL, **Hide Toolbar**, Disable Shared Quotes. |
| [toolbar-host-hover.jpg](pictures/toolbar-host-hover.jpg) | The pointer on the host: a rounded, darker pill behind the host text only (not the link icon). |
| — | The tooltip on back opens below the button, in the same style and wording as the sidebar's ("Go back ⌘ ["). |
| — | The Site Control Center hangs below its toolbar button, with its arrow pointing up. In the sidebar it opens to the right instead. |
| — | Arc's Settings › Advanced. "Allow window dragging from the top of webpages" is on. "Show full URL when Toolbar is enabled" is off; it's the setting behind the host menu's Show Full URL. Arc has no toolbar row in Settings. |
| — | Cmd+L with the toolbar on: the command bar opens centred in the window, as with the toolbar off. It doesn't attach to the toolbar. |
| — | Two pinned extensions, uBlock Origin Lite (with a "1" badge) and Dark Reader, left of the site-controls button, in a 960 pt window. |
| [toolbar-extension-hover.jpg](pictures/toolbar-extension-hover.jpg) | The pointer on Dark Reader's icon: a rounded grey highlight behind it, 32 × 24 like every toolbar button's (first read as about 32 × 28). No tooltip showed within 2 s. |
| — | uBlock's popup: a small titled window over the toolbar, its top-trailing corner at the card's top edge, 40 pt in from the card's trailing edge. |
| — | Dark Reader's popup, from the other icon, opens with its top-trailing corner at exactly the same place. Arc doesn't attach popups to their icon. |
| — | The window at 620 pt: uBlock, the extension farther from site controls, is left out, and the host stays centred on the card. |
| — | The window at 520 pt: both extensions, reload and the link icon are left out. The host is still centred and whole. |
| [toolbar-peek.jpg](pictures/toolbar-peek.jpg) | A Peek of iana.org (Shift+click on example.com's "Learn more"). The tab's toolbar is washed out behind it. The Peek has its own toolbar: back, forward and reload centred 21, 58 and 95 pt from the Peek's leading edge, and the link icon and `iana.org` centred on the Peek. It has no toggle, extensions or site controls; the Peek's own buttons stay beside its top-trailing corner. |
| — | The same iana.org page in the tab: the toolbar takes the header's light blue-grey, the one page where it did. |
| — | SpaceX's black page: the toolbar stays grey, and the 1 pt line falls on black. |

## Toggling

- **Host context menu:** "Show as Toolbar" while it's off, "Hide Toolbar" while it's on.
- **View › Show Toolbar**, ⇧⌘D.

## Layout

```
 sidebar 228                 card (frame unchanged)
+---------------------+ +------------------------------------------------+
| (o)(o)(o) [sb]      | | <-   ->   (R)       (link) host        [sc] [|]|  32 pt
|                     | |------------------------------------------------|  1 pt line
| favorites ...       | |  page                                          |
```

- **Card:** the same frame as with the toolbar off: 10 pt in from the top,
  trailing and bottom edges, touching the sidebar. The toolbar is inside
  the card, at its top.
- **Toolbar:** 32 pt tall, from the card's top. Its background is a light
  grey, 238–239 in Light Mode. Arc kept it on white (GitHub, Apple,
  Wikipedia), black (SpaceX) and orange (Hacker News) page tops. On iana.org
  alone, the toolbar took the page header's light blue-grey (235, 239, 242),
  though that page declares no `theme-color`; the rule is unknown.
- **Line:** 1 pt below the toolbar, about 5% black, drawn over the page's
  top row. It reads 242 over white, 226 over #eee, and HN's orange × 0.95.
- **Glyph centres:** all sit on one line, 16 pt below the card's top.
- **Buttons** (probed 2026-11-22): back, forward and reload report 32 × 24 pt
  accessibility frames, 4 pt below the card's top, and reload's hover
  highlight is the same 32 × 24 (64 × 48 px), with corners of about 6 pt and
  a fill of about 5% black (226 over the toolbar's 238). Every toolbar button
  but the link icon and the host is this size.
- **Glyphs** (ink boxes, probed 2026-11-22): sidebar toggle 16.5 × 13
  (sidebar hidden), back and forward 13 × 10.5, reload 12.5 × 15, link
  12.5 × 12.5, site controls 16 × 16, extension icons 16 × 16. They match SF
  Symbols drawn by SwiftUI at 14 pt (toggle, back, forward, reload), 12 pt
  (link) and 18 pt regular (site controls): smaller than the sidebar's, whose
  toggle in Arc measures 18.5 × 14.5, SF Symbols' 16 pt.
- **Sidebar shown** (from the card's leading edge): back 20.75, forward
  57.75, reload 95. They're 37 pt apart.
- **Sidebar hidden** (card at x = 10): the sidebar toggle at 21, back
  57.75, forward 94.75, reload 132. The same pitch, shifted by one slot.
  [Dia](dia.md#the-toolbar) keeps its toggle there with the sidebar shown too.
- **Host:** the host text is centred on the card, within 0.5 pt. The link
  icon sits before it, about 10 pt from the text, so the icon and text
  together aren't centred. Not checked: whether it drops `www.`, as the
  sidebar's URL field does.
- **Trailing buttons** (from the card's trailing edge): site controls at
  57.25 and split view at 21.25. The site-controls button is always shown,
  not only on hover as in the sidebar's URL field. It fills with the accent
  colour when a Boost applies (Arc only).
- **Copy:** no separate copy button. The link icon before the host
  probably copies the URL, as the sidebar's link button does. Its click
  wasn't tested.

## Window dragging (checked by hand by the owner, 2026-11-15)

- **Toolbar:** its blank areas drag the window whatever the "Allow window
  dragging from the top of webpages" setting says, and a double-click on
  them zooms the window, as on a title bar. Its controls stay clickable.
- **Page strip:** with that setting on, the strip at the top of the page
  still works with the toolbar shown, over about the same area.

## Confirmed by the owner (2026-11-15)

- **Peek:** it covers the toolbar. Arc gives the Peek a toolbar of its own (captured afterwards).
- **Pinned extensions:** they sit to the left of the site-controls button.
- **Context menu:** it's on the toolbar while the toolbar shows, and on the
  sidebar's URL field only while the toolbar is hidden.
- **Tooltip:** "Show sidebar" on the toolbar's toggle while the sidebar is
  hidden.

## Pinned extensions (probed 2026-11-15, two extensions the owner pinned)

From the accessibility tree, in a 960 pt window whose card ends at x = 950:

- **Icons:** each is 16 × 16 pt. Their centres sit 129 pt (uBlock) and 93 pt
  (Dark Reader) from the card's trailing edge, continuing the trailing
  buttons' 36 pt pitch: site controls at 57 and split view at 21.
- **Badge:** a small white badge at the icon's bottom-trailing corner.
- **Popup:** each opens as a titled window whose frame's top-trailing corner
  is at (card's trailing edge − 40, card's top), whichever icon opened it:
  uBlock 637…910 × 40…446, Dark Reader 634…910 × 40…652, in screen points.
- **Narrow windows:**
  - At 620 pt wide, the extension farther from site controls goes first.
  - At 520 pt wide, both extensions, reload and the link icon are gone.
  - The host stays centred on the card throughout, and isn't truncated at
    520 pt.
- **Link icon:** the icon before the host is a button labelled "Copy Current
  URL".
- **Sidebar mode:** with the toolbar off, Arc's sidebar shows no row of
  extension icons.

## Developer Mode

Arc shows its own **Developer Mode** toolbar for `localhost` pages in place of the normal one. The sizes and colours are from window screenshots of 2026-11-25, in Light Mode, at 1 px per point, so to about ±0.5 pt.

![Developer Mode on a localhost page, the pointer on the split button](pictures/developer-mode.jpg)

**The bar:**

- **Size and background:** 40 pt tall from the card's top, where the normal toolbar is 32. Here it's near white, (246, 248, 253) to (252, 251, 255), in faint diagonal stripes: each about 22 pt wide, at 45°, running down to the right, and only about 2 levels of 255 apart. It follows the Space's colour, not the page's.
- **Leading end:** the Site Settings button, an "i" here and a lock on other sites, centred 22 pt from the card's leading edge, then the full URL, with its scheme and port, from 42 pt. The URL is left-aligned and monospaced, about 6.5 pt a character. It's edited in place, on a click or with `Cmd+L`.
- **Trailing end,** centres from the card's trailing edge: Copy Link 332, a line, Capture Window (a picture frame) 276 and Capture (a camera) 248.5, a line, Toggle Console 203.5, Toggle Network Panel (a globe) 175.5 and Inspect Element (crosshairs) 148, a line, Extensions Menu (a puzzle piece) 103, the two pinned extensions 75.5 and 47.5, and Split View Menu 19.5. Buttons in a group are about 28 pt apart. The glyphs are dark blue, as the folder's icon in the sidebar is.
- **In a split,** the pane's header is this bar with × at its end. A pane that isn't focused keeps all its buttons ([split-drag-onto-page.jpg](pictures/split-drag-onto-page.jpg) has the bar at half the width, without ×).
- **Not in the bar** while the sidebar is shown: the sidebar toggle, back, forward, reload and site controls.

**Editing the URL with `Cmd+L`,** measured in Arc 1.174.1 on 2026-11-22, from full-screen captures at 2 px per point:

- **One panel** covers the bar and drops across the page, exactly as wide as the card, its top on the bar's. It has a 1 px dark outline with a light rim inside it, and a long soft shadow: on a white page about 169 of 255 just under it, and about 218 at 50 pt down.
- **First row:** the bar's 40 pt, with the bar's glyph where the bar has it and the URL, all selected, in the bar's monospaced font. Then a 0.5 pt hairline, as wide as the panel.
- **Suggestions:** the command bar's rows, titles with their addresses, 46 pt tall and 50 pt apart, inset 10. The first starts 6 pt under the hairline, and 11.5 pt follow the last: 303.5 pt in all with five rows.

**The sidebar:**

- **Top row:** the sidebar toggle, back, forward and reload stay in it, with the toolbar on or off. A ⌄ after reload lists Reload, Refresh (Ignore Cache) and Clear Cookies and Refresh. In the picture the URL field shows too, reading `localhost`.
- **Rows:** every row of a site in Developer Mode has the host and port under its title, such as `localhost:8765`. The open tab's row also has a dashed outline, about 2 pt wide, yellow and near black in turn, about 6 pt each. A split's row has neither.

**Turning it on and off:**

- **By default** it's on for `localhost`, `127.0.0.1` and `*.localhost`, on any port, and off for `[::1]` and every other site.
- **From** the [Site Control Center](arc-page.md#the-site-control-center), first under "Settings", or View › Developer › "Turn on Developer Mode for this site" ("Turn off…" while it's on), on `Ctrl+D`. In Settings › Shortcuts that key is set to "Use Both", which the page and Arc share.
- **Kept by host,** in `StorableDeveloperModeState.json`: `enabledHosts`, and `disabledDefaultHosts` for the local ones turned off.

Not observed: what a click on the URL lists, the bar with the sidebar hidden, Dark Mode, a long URL or a narrow window, a pinned tab or a favorite, and a Peek of a `localhost` page with the bar.

## Not observed

- Dark Mode's colours, a narrow window's host truncation, and incognito.
- What Show Full URL shows.
- Whether the host drops `www.`, and what a click on the link icon does.
