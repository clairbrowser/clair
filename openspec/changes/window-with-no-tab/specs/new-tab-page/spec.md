# Spec Delta

## MODIFIED Requirements

### Requirement: The command bar opens over the new tab page
The logo and the shortcuts SHALL stay as they are while the command bar is open: they SHALL NOT hide, move or fade when it opens, shows suggestions or closes. The command bar SHALL draw over them.

#### Scenario: A launch
- **WHEN** Clair launches with no tab to show, with the command bar open
- **THEN** the logo and the shortcuts show behind the command bar, where they show with it closed

#### Scenario: Typing
- **WHEN** the user types in that command bar and it lists five suggestions
- **THEN** the suggestions cover part of the logo and the shortcuts, which don't move

### Requirement: A new tab page shows the logo and shortcuts
In a native window, incognito and guest windows included, a new tab page SHALL show Clair's logo, the cabbit's most detailed drawing in one colour, grey, and, below it, a list of keyboard shortcuts, the two centred together in the page, on the page's plain background, in Light and Dark Mode. Nothing else SHALL show in the page: no most-visited sites, search box or other content from Chromium.

#### Scenario: A new window
- **WHEN** the user opens a new window and presses Esc to close the command bar
- **THEN** the page shows the grey logo with the shortcuts below it, centred, and nothing else

#### Scenario: A profile with history
- **WHEN** the user has visited `https://example.com/` many times and opens a new window
- **THEN** the new window's page area shows no tile or link for `example.com`

#### Scenario: Dark Mode
- **WHEN** the system is in Dark Mode and the window shows a new tab page
- **THEN** the page's background is dark, and the logo, the cabbit alone without its tile, and the shortcuts are grey on it

#### Scenario: Light Mode
- **WHEN** the system is in Light Mode and the window shows a new tab page
- **THEN** the logo is the icon's tile in grey with the cabbit cut out of it, so its fur is the page's colour and its eyes, nose, mouth and stripes are grey

#### Scenario: Switching modes
- **WHEN** a window shows a new tab page and the system switches between Light and Dark Mode
- **THEN** the logo changes to that mode's logo without the page being reloaded

### Requirement: A page too small for the shortcuts
When the page is too narrow or too short for the logo and the list with a margin around them, the page SHALL show the logo alone, centred. When it is too small for the logo with its margin, it SHALL show neither. The logo and the rows SHALL never be clipped, squeezed or wrapped, and SHALL come back as soon as the page has room.

#### Scenario: A narrow split pane
- **WHEN** a split's trailing pane shows a tab opened on `chrome://newtab`, and the user drags the divider until the pane is about 250 points wide
- **THEN** the pane shows the logo alone, centred

#### Scenario: A page too small for the logo
- **WHEN** a new tab page is less than 120 points wide or less than 120 points tall
- **THEN** the page shows neither the logo nor the shortcuts

#### Scenario: Room again
- **WHEN** the user drags the divider back to the middle of a 1,400-point window
- **THEN** the pane shows the logo and the four rows

### Requirement: Only while the page is a new tab page
The logo and the shortcuts SHALL show only while the page shown is a new tab page. They SHALL go as soon as a navigation away starts, and SHALL show again when the tab goes back to its new tab page. Each pane of a split SHALL follow its own page.

#### Scenario: Opening a page
- **WHEN** a window shows a tab opened on `chrome://newtab`, and the user presses Cmd+L, types `example.com` and presses Return
- **THEN** the logo and the shortcuts go, and `example.com` loads in the tab

#### Scenario: Going back
- **WHEN** the user then goes back
- **THEN** the tab shows its new tab page with the logo and the shortcuts

#### Scenario: A split with a new tab
- **WHEN** the window shows "News" and the user chooses View › Add Split View
- **THEN** the trailing pane shows the logo and the shortcuts, and the leading pane shows "News" without them

## ADDED Requirements

### Requirement: A window with no tab shows the logo and shortcuts
A window with no tab (`spaces`, "A window with no tab") SHALL show in its page area the logo and shortcuts a new tab page shows, by the same rules: the same rows, the same key caps, the same sizes at which the list and then the logo give way, and neither a control.

#### Scenario: A new window
- **WHEN** the user presses Cmd+N and then Esc
- **THEN** the new window's page area shows the grey logo with the four shortcut rows below it, centred, and nothing else

#### Scenario: After the last tab closes
- **WHEN** the user closes the only tab a window could show and presses Esc
- **THEN** the page area shows the logo and the shortcuts where a new tab page shows them

#### Scenario: A tab shows
- **WHEN** a window shows no tab and the user selects the tab "Docs"
- **THEN** the logo and the shortcuts go, and "Docs" shows

#### Scenario: An incognito window
- **WHEN** the user opens an incognito window and presses Esc
- **THEN** its page area shows the logo and the shortcuts, as a regular window's does

## REMOVED Requirements

### Requirement: Incognito and guest windows keep their own new tab pages
**Reason**: An incognito or guest window opens with no tab, as Arc's does, so Chromium's page that explains the mode no longer opens with it. A tab there can be on the new tab page only where a regular window's can, as one opened on `chrome://newtab` or by an extension, and showing Chromium's page on those alone would be the one place these windows differ.
**Migration**: "A new tab page shows the logo and shortcuts" covers incognito and guest windows. The sidebar's "Incognito" badge is what tells the user the window's mode.
