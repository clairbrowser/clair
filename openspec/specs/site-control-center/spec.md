# site-control-center Specification

## Purpose
Defines the native Site Control Center that the site-controls button opens: the grid of extensions, their pin badges, the tile for adding extensions, the settings for the page's site, the pill that says how secure it is, and the "…" menu, following Arc.

## Requirements

### Requirement: Opening the Site Control Center
Clicking the URL field's site-controls button SHALL open the Site Control Center, a native popover attached below the button with its arrow pointing at it. Clicking the button again, pressing Esc or clicking outside the popover SHALL close it.

#### Scenario: Opening
- **WHEN** the user clicks the site-controls button
- **THEN** the Site Control Center opens attached below the button

#### Scenario: Clicking the button again
- **WHEN** the Site Control Center is open and the user clicks the site-controls button
- **THEN** it closes and doesn't open again

#### Scenario: Esc
- **WHEN** the Site Control Center is open and the user presses Esc
- **THEN** it closes

### Requirement: The Site Control Center's motion
The Site Control Center SHALL open and close with macOS's own popover animation, as Arc's does: it fades in while it grows out of its arrow's tip, and fades out while it shrinks back there. With Reduce Motion on, it SHALL show and go at once. The site-controls button SHALL take a click while the popover is still closing.

#### Scenario: Opening
- **WHEN** the user clicks the site-controls button
- **THEN** the Site Control Center fades in, growing from its arrow's tip

#### Scenario: Closing
- **WHEN** the Site Control Center is open and the user presses Esc or clicks the page
- **THEN** it fades out, shrinking towards its arrow's tip, and the click acts on the page without waiting for it

#### Scenario: Quick clicks
- **WHEN** the user clicks the site-controls button four times as fast as a double click
- **THEN** the Site Control Center opens, closes, opens and closes

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens the Site Control Center and closes it
- **THEN** it shows at once and goes at once, without a fade or a change of size

### Requirement: The keyboard in the Site Control Center
While macOS's keyboard navigation is on, the Site Control Center SHALL open with no control focused, so that no focus ring shows. Tab SHALL then focus its first control, and each further Tab the next, going round to the first after the last; Shift+Tab SHALL go the other way. Esc SHALL close it whether or not a control is focused.

#### Scenario: Opening
- **WHEN** keyboard navigation is on and the user clicks the site-controls button
- **THEN** the Site Control Center opens with no focus ring

#### Scenario: Tab
- **WHEN** it has just opened and the user presses Tab twice
- **THEN** the first control shows a focus ring, and then the second one instead

### Requirement: Button stays while the Site Control Center is open
While the Site Control Center is open, the site-controls button SHALL stay shown, wherever the pointer is.

#### Scenario: Pointer moves into the popover
- **WHEN** the Site Control Center is open and the pointer moves off the sidebar
- **THEN** the site-controls button stays shown

### Requirement: Capture Full Page button
The Site Control Center SHALL have a button at its top, above the "Extensions" heading, as wide as its content, with a camera symbol and "Capture Full Page". It SHALL have the raised look of "Open in Safari" in the protected media message. Clicking it SHALL close the Site Control Center and capture the page it's for (`page-capture`). It SHALL be hidden for a page that can't be captured, and disabled while a capture is running.

#### Scenario: Capturing
- **WHEN** the Site Control Center is open on `https://example.com/` and the user clicks "Capture Full Page"
- **THEN** the Site Control Center closes, and the page's picture opens in Preview without the popover in it

#### Scenario: New tab page
- **WHEN** the Site Control Center opens on the new tab page
- **THEN** it has no capture button, and starts with the "Extensions" heading

#### Scenario: In a Peek
- **WHEN** the user opens the Site Control Center from the Peek's toolbar and clicks "Capture Full Page"
- **THEN** the picture is of the Peek's page

### Requirement: Grid of extensions
Under the heading "Extensions", the Site Control Center SHALL show every extension with an action as an icon tile, in rows of four. Pinned extensions SHALL come first, in their pinned order, followed by the others in alphabetical order of their names as `chrome://extensions` shows them. A tile's tooltip SHALL be the title the extension gives its action for the active tab, or its name when that title is empty, and the same text SHALL be its VoiceOver label.

#### Scenario: Icon size
- **WHEN** the Site Control Center opens with an extension
- **THEN** the extension's tile draws its icon at 16 points, as the sidebar's and the toolbar's tiles do

#### Scenario: Order
- **WHEN** two of ten extensions are pinned and the Site Control Center opens
- **THEN** the two pinned extensions come first in their pinned order, followed by the other eight from A to Z

#### Scenario: Order ignores action titles
- **WHEN** an unpinned extension sets its action's title to text that sorts before every other extension's name, and the Site Control Center opens
- **THEN** its tile keeps its name's place among the unpinned extensions

#### Scenario: Tooltip
- **WHEN** the pointer rests on a tile
- **THEN** a tooltip shows the action's title, or the extension's name when the action has no title

### Requirement: Every row of the grid shows
The Site Control Center SHALL show every row of the grid at once: the popover SHALL grow with the rows, and nothing in it SHALL scroll.

#### Scenario: Many extensions
- **WHEN** the Site Control Center opens with 40 extensions
- **THEN** all 11 rows show, the plus tile among them, and nothing in the popover scrolls

### Requirement: Badges and missing icons in the grid
A tile SHALL show the badge text the extension sets for its action, over the icon as the sidebar's and the toolbar's tiles do, and that text SHALL be its VoiceOver value. The tile of an extension without an icon SHALL show a filled puzzle piece.

#### Scenario: An extension with a badge
- **WHEN** an extension sets its action's badge text to "3" and the Site Control Center opens
- **THEN** its tile shows "3" on its icon, beside the pin badge

#### Scenario: An extension without an icon
- **WHEN** the Site Control Center opens with an extension that has no icon
- **THEN** its tile shows the `puzzlepiece.extension.fill` symbol

### Requirement: Running an extension from the grid
Clicking a tile SHALL close the Site Control Center and run the extension's action as Chromium's toolbar would. Its popup window SHALL open beside the site-controls button.

#### Scenario: Extension with a popup
- **WHEN** the user clicks the tile of an extension whose action has a popup
- **THEN** the Site Control Center closes, and the popup window opens beside the site-controls button

### Requirement: Extensions turned off for the tab
A tile whose extension's action is off for the active tab SHALL be dimmed and SHALL NOT run when clicked. Its pin badge and right-click menu SHALL keep working.

#### Scenario: Clicking a dimmed tile
- **WHEN** an extension's action is off for the active tab and the user clicks its tile
- **THEN** the tile stays dimmed, the action doesn't run, and the Site Control Center stays open

### Requirement: Pin badges
A pinned extension's tile SHALL show a solid pin badge at its bottom-trailing corner. Under the pointer, an unpinned extension's tile SHALL show a faint one. Clicking the badge SHALL pin or unpin the extension and leave the Site Control Center open. Its VoiceOver label SHALL be "Pin" or "Unpin".

#### Scenario: Pinning from the grid
- **WHEN** the pointer rests on an unpinned tile and the user clicks its pin badge
- **THEN** the extension is added to the sidebar's pinned extensions, its badge turns solid, and the Site Control Center stays open

#### Scenario: Unpinning from the grid
- **WHEN** the user clicks a pinned tile's pin badge
- **THEN** the extension leaves the sidebar's pinned extensions, and the Site Control Center stays open

### Requirement: Adding an extension
After the last extension, the grid SHALL end with a tile with a plus, with the tooltip "Add Extension". Clicking it SHALL close the Site Control Center and open the Chrome Web Store in a new tab. It SHALL show even when no extension has an action.

#### Scenario: No extensions installed
- **WHEN** no extension has an action and the Site Control Center opens
- **THEN** the grid shows only the plus tile

#### Scenario: Opening the store
- **WHEN** the user clicks the plus tile
- **THEN** the Site Control Center closes, and the Chrome Web Store opens in a new tab

### Requirement: Settings for the page's site
After the grid of extensions and above the footer, the Site Control Center SHALL show a section headed "Settings", which holds the settings Clair keeps for the site of the active tab's page. The section SHALL be hidden while it has no row to show.

#### Scenario: A page with no site settings
- **WHEN** the Site Control Center opens on the new tab page, which has no row to show
- **THEN** it shows no "Settings" heading, and the footer follows the grid

#### Scenario: A page with two
- **WHEN** the Site Control Center opens on `https://example.com/`
- **THEN** the "Settings" heading shows under the grid, with "Developer Mode" below it, then "Block Ads & Trackers"

#### Scenario: A page with three
- **WHEN** the Site Control Center opens on `https://www.netflix.com/`
- **THEN** "Developer Mode" shows under the heading, then "Block Ads & Trackers", then "Suggest Opening in Safari"

### Requirement: Developer Mode switch
The "Settings" section SHALL show, first, as in Arc, a row labelled "Developer Mode" with a standard macOS switch at its trailing edge, on while the page's site is in developer mode (`developer-mode`). The row SHALL be hidden for pages that aren't `http` or `https`. A click on the label SHALL turn the switch, as one on the switch does.

#### Scenario: A local page
- **WHEN** the Site Control Center opens on `http://localhost:3000/`, where the user changed nothing
- **THEN** the row shows first under the "Settings" heading, with its switch on

#### Scenario: Another site
- **WHEN** the Site Control Center opens on `https://example.com/`, where the user changed nothing
- **THEN** the row shows with its switch off

#### Scenario: The new tab page
- **WHEN** the active tab is the new tab page and the Site Control Center opens
- **THEN** it shows no "Developer Mode" row

### Requirement: Changing the Developer Mode switch
Turning the switch SHALL turn developer mode on or off for the page's site at once, without reloading the page. The Site Control Center SHALL stay open while the site-controls button it opened from still shows, and SHALL close with that button otherwise.

#### Scenario: From the sidebar
- **WHEN** the toolbar is off, the sidebar is shown, and the user opens the Site Control Center from the URL field on `https://example.com/` and turns the switch on
- **THEN** the developer bar shows over the page, and the Site Control Center stays open beside the sidebar's button

#### Scenario: From the toolbar
- **WHEN** the toolbar is on, and the user opens the Site Control Center from it on `https://example.com/` and turns the switch on
- **THEN** the developer bar takes the toolbar's place, and the Site Control Center closes

### Requirement: Suggest Opening in Safari switch
The "Settings" section SHALL show a row labelled "Suggest Opening in Safari" with a standard macOS switch at its trailing edge, on while the protected media message may show on the page's site (`protected-media`) and off while it may not. The row SHALL show when the page matches a known service, when the message has shown for the page, or when the site's setting is off, and SHALL be hidden otherwise. A click on the label SHALL turn the switch, as one on the switch does.

#### Scenario: A known service
- **WHEN** the Site Control Center opens on `https://open.spotify.com/`
- **THEN** the row shows with its switch on

#### Scenario: A page where the message showed
- **WHEN** the message showed on an unlisted page because it tried to play protected media, and the Site Control Center opens there
- **THEN** the row shows with its switch on

#### Scenario: A site turned off earlier
- **WHEN** the setting for an unlisted site is off and the Site Control Center opens on one of its pages
- **THEN** the row shows with its switch off

#### Scenario: Clicking the label
- **WHEN** the row shows with its switch on and the user clicks "Suggest Opening in Safari"
- **THEN** the switch turns off, and the Site Control Center stays open

#### Scenario: An ordinary page
- **WHEN** the Site Control Center opens on `https://example.com/`, where no message has shown
- **THEN** the row doesn't show

### Requirement: Changing the Suggest Opening in Safari switch
Turning the switch off SHALL turn the message off for the page's site, and turning it on SHALL allow it again. Either SHALL leave the Site Control Center open and the page as it is. Turning it on SHALL NOT show the message at once: it shows the next time `protected-media` calls for it.

#### Scenario: Turning it off
- **WHEN** the user turns the switch off on `https://www.netflix.com/browse`
- **THEN** the Site Control Center stays open, the page doesn't reload, and Netflix's pages show no message from then on

#### Scenario: A subdomain later
- **WHEN** the switch was turned off on `https://www.netflix.com/` and the Site Control Center opens on `https://help.netflix.com/`
- **THEN** the row shows with its switch off

#### Scenario: Turning it back on
- **WHEN** the user turns the switch on again on a Netflix page
- **THEN** no message shows then, and one shows the next time a tab arrives at Netflix

### Requirement: Site Info
The Site Control Center's footer SHALL have a pill for the page's site. Clicking it SHALL close the Site Control Center and open Chromium's page info for the active tab, attached to the site-controls button, showing its connection security and permissions. While the pill reads anything but "Site Info", that SHALL be its VoiceOver hint. The pill SHALL be hidden for `chrome:`, `devtools:`, `view-source:` and `file:` pages.

#### Scenario: HTTPS page
- **WHEN** the active tab shows an HTTPS page and the user clicks the pill
- **THEN** the Site Control Center closes, and page info opens attached to the site-controls button and shows that the connection is secure

#### Scenario: New tab page
- **WHEN** the active tab is the new tab page and the Site Control Center opens
- **THEN** its footer shows no pill

### Requirement: The connection in the pill
The pill SHALL say how secure Chromium rates the page: a closed lock and "Secure" where it rates the page as secure, the red crossed-out lock of the URL field and "Not Secure" where it warns about the page or rates it as dangerous, and "Site Info" with no lock where it does neither. It SHALL follow the page as that changes.

#### Scenario: A secure page
- **WHEN** the active tab shows `https://example.com/` and the Site Control Center opens
- **THEN** the pill reads "Secure" beside a closed lock

#### Scenario: A certificate error
- **WHEN** the active tab shows an HTTPS page the user reached past a certificate warning
- **THEN** the pill reads "Not Secure" beside a red crossed-out lock

#### Scenario: Plain HTTP
- **WHEN** the active tab shows `http://example.com/`
- **THEN** the pill reads "Not Secure" beside a red crossed-out lock

#### Scenario: A page Chromium rates neither way
- **WHEN** the active tab shows `http://localhost:3000/`, `about:blank`, an extension's page or a page that failed to load
- **THEN** the pill reads "Site Info" with no lock, and clicking it opens page info

### Requirement: More menu
The footer's trailing end SHALL have a "…" button whose menu offers "Manage Extensions…", which opens Chromium's extensions page in a new tab, "Add Extension…", which opens the Chrome Web Store in a new tab, and "All Site Settings…", which opens Chromium's site settings in a new tab. Choosing an item SHALL close the Site Control Center.

#### Scenario: Manage Extensions
- **WHEN** the user chooses "Manage Extensions…" in the "…" menu
- **THEN** the Site Control Center closes, and `chrome://extensions` opens in a new tab

#### Scenario: All Site Settings
- **WHEN** the user chooses "All Site Settings…" in the "…" menu
- **THEN** the Site Control Center closes, and Chromium's site settings open in a new tab

### Requirement: Closing when its button goes away
The Site Control Center SHALL close when the site-controls button it's attached to stops showing: the toolbar or the sidebar's URL field being hidden, the page going full screen, the button's pane losing the focus, or the button's Peek closing, expanding or being hidden with its tab. It SHALL NOT move to another site-controls button. Once it has closed, any site-controls button that shows SHALL open it again with one click.

#### Scenario: Hiding the toolbar
- **WHEN** the Site Control Center is open from the toolbar's site-controls button and the user chooses View › Hide Toolbar
- **THEN** it closes, and one click on the sidebar's site-controls button opens it there

#### Scenario: The other pane takes the focus
- **WHEN** the Site Control Center is open from the focused pane's header and the other pane becomes the focused one
- **THEN** it closes and doesn't open beside the other pane's button

#### Scenario: The Peek closes
- **WHEN** the Site Control Center is open from the Peek's toolbar and the Peek closes
- **THEN** it closes and doesn't open beside the tab's toolbar's button

### Requirement: Block Ads & Trackers switch
The "Settings" section SHALL show, second, a row labelled "Block Ads & Trackers" with a standard macOS switch at its trailing edge. While at least one category of content blocking is on (`content-blocking`), the switch SHALL be on when the site of the active tab's page isn't excluded and off when it is; "The switch while nothing is blocked" covers the rest. The row SHALL be hidden for pages that aren't `http` or `https`. A click on the label SHALL turn the switch, as one on the switch does.

#### Scenario: A site that isn't excluded
- **WHEN** "Block ads" is on and the Site Control Center opens on `https://example.com/`
- **THEN** the row shows under the "Settings" heading with its switch on

#### Scenario: The new tab page
- **WHEN** the active tab is the new tab page and the Site Control Center opens
- **THEN** it shows no "Block Ads & Trackers" row

### Requirement: Switching blocking off for a site
Turning the switch off SHALL exclude the page's site from every category of content blocking, cookie banners and pop-ups included; turning it on SHALL stop excluding it. Either SHALL reload the active tab, so the page shows the change, and leave the Site Control Center open. Other open tabs of the site SHALL change when they next load.

#### Scenario: Turning it off
- **WHEN** the user turns the switch off on `https://news.example.com/article`
- **THEN** `example.com` is excluded, the tab reloads with nothing blocked, and the Site Control Center stays open

#### Scenario: Turning it back on
- **WHEN** the user then turns the switch on
- **THEN** `example.com` is no longer excluded, and the tab reloads with blocking applied

#### Scenario: A page on localhost
- **WHEN** the user turns the switch off on `http://localhost:3000/`
- **THEN** `localhost` is excluded, and the tab reloads with nothing blocked

#### Scenario: Opening it on a subdomain later
- **WHEN** `example.com` is excluded and the Site Control Center opens on `https://shop.example.com/`
- **THEN** the switch is off

### Requirement: The switch while nothing is blocked
While every category of content blocking is off, the switch SHALL show off and SHALL be disabled, and the site's exclusion SHALL stay as it was.

#### Scenario: All categories off
- **WHEN** the user turned "Block ads", "Block trackers" and "Block cookie banners" off and opens the Site Control Center on `https://example.com/`
- **THEN** the row's switch is off, and a click on it or on its label changes nothing

#### Scenario: A category turned back on
- **WHEN** `example.com` was excluded, every category was turned off, and "Block ads" is turned on again
- **THEN** the switch on `example.com` is off and can be changed, and the site is still excluded
