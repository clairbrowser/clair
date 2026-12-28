## ADDED Requirements

### Requirement: A pressed switcher item
While a switcher item is pressed, all of it SHALL shrink to 93 % of its size about its middle, over 0.15 seconds, eased out, showing its fill and its icon in full colour, and go back on release, or once the press leaves the item or becomes a drag. With Reduce Motion on, it SHALL change at once.

#### Scenario: Press
- **WHEN** the user holds the mouse button down on another Space's item
- **THEN** the item's fill and its icon, in full colour, shrink together a little, without turning fainter

#### Scenario: A drag
- **WHEN** the user then moves the pointer 4 points along the strip
- **THEN** the item goes back to its full size and follows the pointer

### Requirement: The compact strip's motion
In a compact strip, the items SHALL slide to their places over 0.2 seconds, eased out, their dots growing and shrinking and their icons fading with them, as the pointer makes another item the wide one. A change of the current Space SHALL change them at once, and so SHALL the pointer with Reduce Motion on.

#### Scenario: Pointing at another Space
- **WHEN** the strip is compact, the window shows the first Space, and the pointer moves onto the fourth's item
- **THEN** the fourth's item widens over 0.2 seconds as the first's narrows to a small dot, and the items between them slide to their new places

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, the strip is compact and the pointer moves onto another Space's item
- **THEN** the items are in their new places and sizes at once

### Requirement: A dragged switcher item stops at the strip's ends
While a Space's item is dragged along the switcher, it SHALL follow the pointer no further than the strip's first and last place.

#### Scenario: Dragging past the end
- **WHEN** the Spaces are "Home", "Work" and "Travel", and the user drags "Travel"'s item to the left, past the downloads button
- **THEN** the item stops in the first place, and dropping it there makes "Travel" the first Space

## MODIFIED Requirements

### Requirement: A pressed icon button
While an icon button is pressed, its highlight SHALL shrink to 93 % of its size about its middle and its glyph SHALL turn to 92 % opacity, both over 0.15 seconds, and back on release. The sidebar button, the button that copies the URL and the site-controls button SHALL shrink whole instead, their glyphs included, in the sidebar and in the toolbar. With Reduce Motion on, a press SHALL show at once. Tiles, pills and badges SHALL dim to three quarters instead; the Space switcher's items have a press of their own ("A pressed switcher item").

#### Scenario: Press
- **WHEN** the user holds the mouse button down on a hovered tab's close button
- **THEN** the highlight behind the × shrinks a little and the × darkens, without the button turning fainter

#### Scenario: Letting go over an entry
- **WHEN** the user holds back until the history menu opens, moves the pointer onto an entry and lets go
- **THEN** the tab goes to that page

#### Scenario: Press dragged off
- **WHEN** the pointer leaves the button during a press
- **THEN** the button goes back to its resting look

### Requirement: Keys in the plus menu
The keyboard SHALL be the plus menu's while it's open, and go back where it was when it closes without a choice. While a row is highlighted, Up and Down SHALL move the highlight over the rows, going round the ends, and Return SHALL choose the highlighted row and close the popover. Once the pointer has left the rows and none is highlighted, Down SHALL highlight the first row that can be chosen and Up the last, and Return SHALL do nothing; Esc SHALL still close the popover.

#### Scenario: Return
- **WHEN** the plus menu has just opened and the user presses Return
- **THEN** the popover closes and the command bar opens for a new tab

#### Scenario: Return with no row highlighted
- **WHEN** no row is highlighted and the user presses Return
- **THEN** the popover stays open and nothing is made

#### Scenario: Down with no row highlighted
- **WHEN** no row is highlighted and the user presses Down
- **THEN** New Space is highlighted

#### Scenario: Up with no row highlighted
- **WHEN** no row is highlighted and the user presses Up
- **THEN** New Tab is highlighted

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

### Requirement: The plus button while its menu is open
While the plus menu is open, the plus button's glyph SHALL be a ×: the plus SHALL start to turn into it as soon as the popover opens, and back as soon as it closes, each way on a spring that goes a little past its end and settles. The button SHALL show its hover fill meanwhile, wherever the pointer is. With Reduce Motion, the glyph SHALL change without turning. VoiceOver SHALL read the button as a menu button named "New" either way, and the popover's rows as a menu's items.

#### Scenario: Opening
- **WHEN** the user clicks the plus button
- **THEN** the plus turns an eighth of a turn into a ×, going a little past it and back, and the button keeps its hover fill as the pointer moves onto the popover

#### Scenario: Closing
- **WHEN** the plus menu closes
- **THEN** the × turns back into a plus, and the button's fill goes unless the pointer is on it

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the plus menu opens
- **THEN** the button shows a × at once

#### Scenario: VoiceOver
- **WHEN** VoiceOver's cursor is on the plus button and the user presses it
- **THEN** the popover opens, and VoiceOver reads New Tab as a menu item

### Requirement: The keyboard after a rename
When a name field in the sidebar ends its edit, the keyboard SHALL go to the active tab's page: a tab's or a folder's name, ended by Return, by Esc or by a click outside the field, and a Space's name, ended by Return, by "Done", by Esc, by Tab or by a click outside the field. It SHALL NOT when something else has taken the keyboard, such as another field or the command bar.

#### Scenario: Renaming a tab
- **WHEN** the user double-clicks a tab's row, types a name and presses Return
- **THEN** the row shows the name, and the next key pressed goes to the page

#### Scenario: Cancelling a Space's rename
- **WHEN** the user chooses Rename Space… and presses Esc
- **THEN** the Space keeps its name, and the next key pressed goes to the page

#### Scenario: Another field takes the keyboard
- **WHEN** a tab's name is being edited and the user clicks the URL field, which opens the command bar
- **THEN** the rename ends and the keyboard is in the command bar

### Requirement: The keyboard after the Space's other edits
The keyboard SHALL go to the active tab's page when Tab leaves a Space's name field, which ends its edit, with no control to go on to, when the Space's icon picker closes, and when the New Space form is cancelled, unless something else has taken it.

#### Scenario: Cancelling the New Space form
- **WHEN** the user chooses New Space… and presses Esc
- **THEN** the form closes, and the next key pressed goes to the page

#### Scenario: Tab from a Space's name
- **WHEN** the user chooses Rename Space… and presses Tab
- **THEN** the field closes, and the next key pressed goes to the page

### Requirement: Space switcher follows the sidebar's width
As in Arc, the footer's Space switcher SHALL follow the sidebar's width. Its items SHALL narrow evenly when the room between the buttons runs out. Once they would be narrower than 22 points, the strip SHALL be compact: every Space's item but the current one's SHALL be a small dot, icons too, while the current one's SHALL keep 22 points, the others narrowing to 8 at the least, and show its icon or its dot. The strip SHALL turn compact, and whole again, without an animation.

#### Scenario: Switcher in a narrow sidebar
- **WHEN** there are nine Spaces, the second with an icon, the window shows the first, and the user narrows the sidebar from 400 to 228 points
- **THEN** the switcher's items narrow, and at 228 points the second Space's item and the seven without an icon are small dots, and the first's is a larger, darker dot

#### Scenario: Switcher in a wide sidebar
- **WHEN** there are three Spaces, or nine in a sidebar of 300 points or wider
- **THEN** each item shows its Space's icon, or a dot for a Space without one

#### Scenario: Items of exactly 22 points
- **WHEN** the sidebar is narrowed until the switcher's items are exactly 22 points wide, then by one more point
- **THEN** every item shows its icon or its dot at 22 points, and the strip is compact one point narrower

### Requirement: Switcher item under the pointer
In a whole strip, the item under the pointer SHALL show a fill, and its icon in full colour or its dot darker, with no item moving. In a compact strip, as in Arc, the item under the pointer SHALL be the wide one, showing its Space's icon in full colour or the large dot, while the current Space's item is a small dot like the others, and no fill SHALL show. The strip's width SHALL stay the same. When the pointer leaves the strip, the current Space's item SHALL be the wide one again.

#### Scenario: Hovering in a whole strip
- **WHEN** the strip is whole and the pointer is on the item of a Space that isn't current and has an icon
- **THEN** the item shows the hover fill and its icon in full colour, and every item keeps its frame

#### Scenario: Hovering another Space in a compact strip
- **WHEN** the strip is compact, the window shows the first Space, and the pointer is on the item of the fourth, which has an icon
- **THEN** the fourth's item is 22 points wide and shows its icon in full colour without a fill, the first's is a small dot, and the strip is as wide as before

#### Scenario: Leaving a compact strip
- **WHEN** the pointer then leaves the switcher
- **THEN** the first Space's item is the wide one again, and the fourth's is a small dot

#### Scenario: Hovering the current Space in a compact strip
- **WHEN** the strip is compact and the pointer is on the current Space's item
- **THEN** the strip looks as it does without the pointer

### Requirement: Space switcher motion
The switcher SHALL animate what changes in it. In a whole strip, an icon's colour, a dot's darkness and the hover fill SHALL fade over 0.25 seconds as the pointer comes and as it leaves, and the icons of the Space left and the Space shown SHALL fade in under 0.2 seconds. With Reduce Motion on, each of these SHALL change at once.

#### Scenario: Switching Spaces in a whole strip
- **WHEN** the strip is whole, the window shows the third Space and the user presses Ctrl+4
- **THEN** the third Space's icon fades to grey as the fourth's takes its colour, and no item moves

#### Scenario: Switching Spaces in a compact strip
- **WHEN** the strip is compact, the window shows the fourth Space and the user presses Ctrl+1
- **THEN** the first Space's item is the wide one, the fourth's a small dot and the items between them in their new places at once, without a slide

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, the strip is whole and the pointer moves onto another Space's item
- **THEN** the item shows its fill and its full colour at once

### Requirement: Space switcher scrolls when it doesn't fit
With more Spaces than the switcher's room holds at its items' narrowest, the strip SHALL keep its room between the footer's buttons, be clipped at its ends and scroll sideways, as Arc's, without a visible scroller. The downloads button and the plus button SHALL keep their places. When the current Space changes, the strip SHALL scroll just far enough to show that Space's item whole. Hovering an item and its tooltip SHALL work as in a strip that fits.

#### Scenario: More Spaces than fit
- **WHEN** there are fourteen Spaces in a sidebar of 164 points
- **THEN** the plus button is where it is with two Spaces, the strip ends before it, the last Spaces' items are out of sight, and no scroller shows

#### Scenario: Scrolling the strip
- **WHEN** the user then scrolls sideways over the switcher
- **THEN** the items move under the pointer until the last Space's item shows, and clicking it shows that Space

#### Scenario: Switching to a Space out of sight
- **WHEN** the strip shows its first items, the window shows the first Space, and the user chooses the fourteenth from the Spaces menu
- **THEN** the strip scrolls until the fourteenth Space's item shows whole, as the wide item

#### Scenario: Spaces that fit
- **WHEN** there are eight Spaces in a sidebar of 164 points
- **THEN** every item shows and the strip doesn't scroll
