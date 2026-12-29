# new-tab-page Specification

## Purpose

Defines what a new tab page, and a window with no tab, show in a native browser window: Clair's logo and a short list of keyboard shortcuts, in place of Chromium's most-visited sites. When a window shows no tab is defined by `spaces` and `browser-window`, and when a new tab page opens by `split-view`.

## Requirements

### Requirement: A new tab page shows the logo and shortcuts
In a native window, incognito and guest windows included, a new tab page SHALL show Clair's logo, the cabbit's most detailed drawing in one colour, grey, and, below it, a list of keyboard shortcuts, the two centred together in the page, on the page's plain background, in Light and Dark Mode. In an incognito window the cabbit SHALL wear sunglasses, whatever the system's mode. Nothing else SHALL show in the page: no most-visited sites, search box or other content from Chromium.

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

#### Scenario: Incognito
- **WHEN** the system is in Light or Dark Mode and an incognito window shows a new tab page
- **THEN** the logo is the grey cabbit alone without its tile, on the window's dark background, with sunglasses in place of its eyes

#### Scenario: Switching modes
- **WHEN** a window shows a new tab page and the system switches between Light and Dark Mode
- **THEN** the logo changes to that mode's logo without the page being reloaded

### Requirement: The shortcuts listed
The list SHALL hold four rows in this order, each a label with its keys, every key drawn as its own key cap: "Open Location Bar" with ⌘ and L; "Copy Page URL" with ⇧, ⌘ and C; "Open Link in Split View" with ⌥ and Click; "Open Link in Peek" with ⇧ and Click. The labels, and the word Click that VoiceOver reads, SHALL be in Clair's language. The list SHALL be the same in every window and Space.

#### Scenario: The four rows
- **WHEN** a window shows a new tab page large enough for the list
- **THEN** it lists Open Location Bar ⌘ L, Copy Page URL ⇧ ⌘ C, Open Link in Split View ⌥ Click and Open Link in Peek ⇧ Click, top to bottom, with each key in its own key cap and every cap the same size

#### Scenario: A shortcut does what its row says
- **WHEN** a window shows a page and the user presses the keys of the "Copy Page URL" row
- **THEN** the page's address is copied

### Requirement: Key caps of one size
Every key cap SHALL be the same size, so the rows' caps line up in columns from the list's trailing edge. The modifiers and Click SHALL be drawn as symbols, Click as a pointer with rays, and L and C as letters, all in the same colour.

#### Scenario: The caps line up
- **WHEN** a window shows a new tab page large enough for the list
- **THEN** the last cap of each row is the same width and ends at the same edge, and so is the one before it, the ⌥ cap of "Open Link in Split View" lining up with the ⌘ cap of "Open Location Bar"

#### Scenario: Click as a symbol
- **WHEN** a window shows the list
- **THEN** the Click cap shows a pointer with rays, in a cap as wide as the L cap, with no word in it

### Requirement: The logo and shortcuts are not controls
The logo and the rows SHALL NOT react to the pointer or take the keyboard: a click on them SHALL do what a click on a blank part of the page does, a split's pane included. VoiceOver SHALL read each row as its label with its keys, and SHALL skip the logo.

#### Scenario: Clicking a row
- **WHEN** the user clicks the "Open Location Bar" row
- **THEN** the command bar doesn't open, and nothing else changes

#### Scenario: Clicking in a split's other pane
- **WHEN** a split's trailing pane shows a new tab page, the leading pane is focused, and the user clicks the logo in the trailing pane
- **THEN** the trailing pane is focused

#### Scenario: VoiceOver
- **WHEN** VoiceOver moves through a new tab page large enough to show the logo and the list
- **THEN** it reads four items, the first "Open Location Bar" with its keys ⌘ L, and none for the logo

### Requirement: The command bar opens over the new tab page
The logo and the shortcuts SHALL stay as they are while the command bar is open: they SHALL NOT hide, move or fade when it opens, shows suggestions or closes. The command bar SHALL draw over them.

#### Scenario: A launch
- **WHEN** Clair launches with no tab to show, with the command bar open
- **THEN** the logo and the shortcuts show behind the command bar, where they show with it closed

#### Scenario: Typing
- **WHEN** the user types in that command bar and it lists five suggestions
- **THEN** the suggestions cover part of the logo and the shortcuts, which don't move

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
- **THEN** its page area shows the logo, the cabbit in sunglasses, and the shortcuts, where a regular window's does
