# Spec Delta

## MODIFIED Requirements

### Requirement: Tooltips in Arc's wording
The sidebar's controls SHALL have Clair's own tooltips, never the system's, in Arc's wording and with their shortcuts: "Hide sidebar" ("Show sidebar" while hidden, "Lock sidebar" while the hidden sidebar is revealed), "Go back", "Go forward", "Reload this page" or "Stop loading this page", "Copy URL", "Site Control Center", "Close tab" and "More options"; also "Downloads", and a pinned extension's action title, or its name when that's empty. The footer's plus button SHALL show no tooltip, as Arc's.

#### Scenario: Tooltip on back
- **WHEN** the pointer rests on the back button
- **THEN** a tooltip reads "Go back"

#### Scenario: Tooltip on a tab's close button
- **WHEN** the pointer rests on a tab's close button
- **THEN** a tooltip reads "Close tab" with the keys ⌘ and W

#### Scenario: Tooltip on the revealed sidebar's button
- **WHEN** the toolbar is off, the hidden sidebar is revealed and the pointer rests on its sidebar button
- **THEN** a tooltip reads "Lock sidebar"

#### Scenario: Tooltip on the toolbar's sidebar button
- **WHEN** the toolbar is shown, the sidebar is hidden, and the pointer rests on the toolbar's sidebar button
- **THEN** a tooltip reads "Show sidebar" with the keys ⌘ and S

#### Scenario: Tooltip on a pinned extension
- **WHEN** a pinned extension has set its action's title to "3 logins for this site" and the pointer rests on its tile
- **THEN** a tooltip reads "3 logins for this site"

#### Scenario: No tooltip on the plus button
- **WHEN** the pointer rests on the footer's plus button
- **THEN** no tooltip shows

### Requirement: Sidebar footer
The sidebar SHALL end in a footer, as in Arc, however short the tab list is: the downloads button leading, the Space switcher in the middle and a plus button trailing. The switcher SHALL show one item per Space, the current one darker, and SHALL be absent with one Space and in incognito and guest windows. The plus button SHALL open the plus menu. While the tab list scrolls, a thin line SHALL separate it from the footer.

#### Scenario: Plus menu
- **WHEN** the user clicks the footer's plus button
- **THEN** a popover shows New Space, New Folder and New Tab with ⌘T, and choosing New Tab opens the command bar for a new tab

#### Scenario: Line above the footer
- **WHEN** the window has more tabs than the list can show
- **THEN** a line shows between the list and the footer, and it goes once tabs are closed until the rest fit

#### Scenario: Switcher with two Spaces
- **WHEN** there are two Spaces and the window shows the first
- **THEN** the footer shows two items between the downloads button and the plus, the first darker

#### Scenario: One Space
- **WHEN** there is one Space
- **THEN** the footer shows no switcher

### Requirement: Plus menu
The footer's plus menu SHALL be a popover of Clair's own, as Arc's, never a system menu. It SHALL offer New Space, New Folder (`tab-folders`), a line and New Tab (⌘T), which opens the command bar as Cmd+T does, as in Arc but without its Easel, Boost and Split rows. Each row SHALL show an icon before its title, and New Tab its shortcut at its trailing end. Incognito and guest windows SHALL offer New Tab only.

#### Scenario: The items
- **WHEN** the user clicks the footer's plus button
- **THEN** the popover shows New Space, New Folder, a line and New Tab with ⌘T, each with its icon

#### Scenario: Incognito
- **WHEN** the user clicks the plus button of an incognito window
- **THEN** the popover shows New Tab only

#### Scenario: New Space
- **WHEN** the user chooses New Space in the popover
- **THEN** the popover closes and the New Space form shows

#### Scenario: New Folder
- **WHEN** the user chooses New Folder in the popover
- **THEN** the popover closes and a new folder shows among the pinned tabs with its name field open

### Requirement: A revealed sidebar waits for its popovers
While the Site Control Center, the downloads list, a folder's popover (`tab-folders`) or the plus menu is open from a revealed sidebar, the sidebar SHALL stay revealed, wherever the pointer is. Once the popover closes, the sidebar SHALL conceal as usual if the pointer is outside it.

#### Scenario: Site Control Center open
- **WHEN** the Site Control Center is open from a revealed sidebar and the pointer moves over the page
- **THEN** the sidebar stays revealed

#### Scenario: Downloads list open
- **WHEN** the downloads list is open from a revealed sidebar and the pointer moves over the page
- **THEN** the sidebar stays revealed

#### Scenario: A folder's popover open
- **WHEN** a folder's popover shows beside a revealed sidebar and the pointer moves into it
- **THEN** the sidebar stays revealed

#### Scenario: The plus menu open
- **WHEN** the plus menu is open from a revealed sidebar and the pointer moves into it, over the page
- **THEN** the sidebar stays revealed

#### Scenario: The popover closes
- **WHEN** a popover open from a revealed sidebar closes and the pointer is over the page
- **THEN** the sidebar conceals

#### Scenario: A folder's popover goes
- **WHEN** the pointer leaves a folder's popover for the page, and the popover goes
- **THEN** the sidebar conceals

## ADDED Requirements

### Requirement: The plus menu's place and look
The plus menu SHALL show above the footer, 210 pt wide at every sidebar width, with an arrow on its bottom edge that points at the plus button, as in Arc. Its trailing edge SHALL line up with the button's where the window has room, and it SHALL otherwise start 6 pt inside the window's leading edge and reach over the page, the arrow still on the button. Its highlight and lines SHALL be tinted with the Mac's accent colour, where Arc's take the Space's colour, in Light and in Dark Mode.

#### Scenario: A wide sidebar
- **WHEN** the sidebar is 300 pt wide and the user clicks the plus button
- **THEN** the popover is 210 pt wide, its trailing edge at the button's, its arrow pointing at the button

#### Scenario: The narrowest sidebar
- **WHEN** the sidebar is 164 pt wide and the user clicks the plus button
- **THEN** the popover is 210 pt wide, starts 6 pt inside the window's leading edge and reaches over the page, and its arrow points at the middle of the button

#### Scenario: Dark Mode
- **WHEN** the Mac is in Dark Mode and the plus menu is open
- **THEN** the popover's surface is dark, with white titles and icons

#### Scenario: Another accent colour
- **WHEN** the Mac's accent colour is green and the plus menu is open
- **THEN** the highlighted row and the line are tinted green

### Requirement: Opening the plus menu
The plus menu SHALL open as the plus button is pressed, not as it's released, as in Arc. Holding the press, moving onto a row and releasing there SHALL choose that row, so one press and release makes a choice. A quick click on the button SHALL leave the popover open. Releasing a press that was held, on the button or anywhere else but a row, SHALL close it, choosing nothing.

#### Scenario: The press
- **WHEN** the user presses the plus button and holds
- **THEN** the popover is open before the button is released

#### Scenario: Press, move and release
- **WHEN** the user presses the plus button, moves onto New Folder while holding, and releases
- **THEN** the popover closes and a new folder shows with its name field open

#### Scenario: A quick click
- **WHEN** the user clicks the plus button, releasing at once
- **THEN** the popover stays open

#### Scenario: Held and released on the button
- **WHEN** the user presses the plus button, holds for a second without moving, and releases
- **THEN** the popover closes and nothing is made

#### Scenario: Released away from the rows
- **WHEN** the user presses the plus button, moves over the page while holding, and releases
- **THEN** the popover closes and nothing is made

### Requirement: Choosing in the plus menu
New Tab SHALL be highlighted as the plus menu opens, as in Arc. The row under the pointer SHALL take the highlight, and when the pointer leaves the rows, no row SHALL be highlighted. A click on a row SHALL choose it and close the popover.

#### Scenario: Opening
- **WHEN** the user clicks the plus button
- **THEN** New Tab is highlighted

#### Scenario: The pointer
- **WHEN** the pointer moves onto New Folder
- **THEN** New Folder is highlighted, and New Tab isn't

#### Scenario: The pointer leaves
- **WHEN** the pointer moves from New Folder to the page outside the popover
- **THEN** no row is highlighted

#### Scenario: A click on a row
- **WHEN** the user clicks New Tab in the popover
- **THEN** the popover closes and the command bar opens for a new tab

### Requirement: Keys in the plus menu
The keyboard SHALL be the plus menu's while it's open, and go back where it was when it closes without a choice. While a row is highlighted, Up and Down SHALL move the highlight over the rows, going round the ends, and Return SHALL choose the highlighted row and close the popover. Once the pointer has left the rows and none is highlighted, Up, Down and Return SHALL do nothing, as in Arc; Esc SHALL still close the popover.

#### Scenario: Return
- **WHEN** the plus menu has just opened and the user presses Return
- **THEN** the popover closes and the command bar opens for a new tab

#### Scenario: Return with no row highlighted
- **WHEN** no row is highlighted and the user presses Return
- **THEN** the popover stays open and nothing is made

#### Scenario: Down with no row highlighted
- **WHEN** no row is highlighted and the user presses Down
- **THEN** no row is highlighted

#### Scenario: Esc with no row highlighted
- **WHEN** no row is highlighted and the user presses Esc
- **THEN** the popover closes

#### Scenario: Down from New Space
- **WHEN** the plus menu has just opened and the user presses Down
- **THEN** New Space is highlighted

#### Scenario: Up past the first row
- **WHEN** New Space is highlighted and the user presses Up
- **THEN** New Tab is highlighted

#### Scenario: One row
- **WHEN** the plus menu of an incognito window is open and the user presses Down
- **THEN** New Tab stays highlighted

### Requirement: Closing the plus menu
The plus menu SHALL close on Esc, on a click outside it, on a click on the plus button, when a row is chosen, and when its window stops being the one the user works in. A click that closes it SHALL do nothing else, as in Arc: a click on a tab's row SHALL NOT show that tab. It SHALL fade in and out, as Arc's, and with Reduce Motion show and go at once.

#### Scenario: Esc
- **WHEN** the user types in a page, opens the plus menu and presses Esc
- **THEN** the popover closes, nothing is made, and the next key pressed goes to the page

#### Scenario: A click on a tab
- **WHEN** the plus menu is open and the user clicks a tab's row
- **THEN** the popover closes and the tab shown doesn't change

#### Scenario: A click on the button
- **WHEN** the plus menu is open and the user clicks the plus button
- **THEN** the popover closes and doesn't open again

#### Scenario: Another app
- **WHEN** the plus menu is open and the user switches to another app
- **THEN** the popover closes

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user clicks the plus button
- **THEN** the popover shows without a fade

### Requirement: The plus button while its menu is open
While the plus menu is open, the plus button's glyph SHALL be a ×, as in Arc: the plus SHALL turn into it as the popover opens, and back as it closes. The button SHALL show no hover fill meanwhile. With Reduce Motion, the glyph SHALL change without turning. VoiceOver SHALL read the button as a menu button named "New" either way, and the popover's rows as a menu's items.

#### Scenario: Opening
- **WHEN** the user clicks the plus button
- **THEN** the plus turns an eighth of a turn into a ×, and the button's hover fill goes though the pointer is on it

#### Scenario: Closing
- **WHEN** the plus menu closes
- **THEN** the × turns back into a plus

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the plus menu opens
- **THEN** the button shows a × at once

#### Scenario: VoiceOver
- **WHEN** VoiceOver's cursor is on the plus button and the user presses it
- **THEN** the popover opens, and VoiceOver reads New Tab as a menu item
