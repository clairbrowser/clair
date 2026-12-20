# Spec Delta

## MODIFIED Requirements

### Requirement: When the popover shows
The popover SHALL show once the pointer has rested on the row for about 0.4 seconds, also on a folder just closed under it, its first frame coming about 0.45 seconds after the pointer reached the row, as in Arc. It SHALL NOT show for an open folder, for one without tabs at any depth, in a window that isn't key, during a drag, while a menu is open, or while the folder is renamed. While it shows, the folder's row SHALL stay highlighted, as in Arc.

#### Scenario: Resting
- **WHEN** the pointer comes to the row of a closed folder that holds tabs, and rests there
- **THEN** the popover's first frame shows about 0.45 seconds later

#### Scenario: Passing over
- **WHEN** the pointer crosses a closed folder's row without resting on it
- **THEN** no popover shows

#### Scenario: Closing the folder
- **WHEN** the user clicks the open folder "Docs" to close it, and leaves the pointer on its row
- **THEN** the popover of "Docs" shows

#### Scenario: An open folder
- **WHEN** the pointer rests on an open folder's row
- **THEN** no popover shows

#### Scenario: No tabs
- **WHEN** the pointer rests on the row of a closed folder that holds only an empty folder
- **THEN** no popover shows

#### Scenario: A drag
- **WHEN** the user drags a Today tab over a closed folder's row and holds it there
- **THEN** no popover shows, and the row shows what the drop would do

#### Scenario: Renaming
- **WHEN** a closed folder's name is in its field, and the pointer rests on its row
- **THEN** no popover shows

### Requirement: When the popover goes
With nothing typed, the popover SHALL go about 0.1 seconds after the pointer has left the row, the popover and the room between them, as in Arc. With text typed, it SHALL stay wherever the pointer is. Esc, a click outside it, the window losing the keyboard to another window, and anything that keeps it from showing SHALL close it at once. After Esc it SHALL NOT show again until the pointer has left the row. As it goes, the keyboard SHALL go back to where it was, unless a tab was chosen.

#### Scenario: Into the popover
- **WHEN** the popover shows, and the pointer moves from the folder's row straight into it
- **THEN** the popover stays, and the folder's row stays highlighted

#### Scenario: Slowly into the popover
- **WHEN** the popover shows, and the pointer moves slowly from the folder's row across the gap into it
- **THEN** the popover stays

#### Scenario: Leaving
- **WHEN** the popover shows with nothing typed, and the pointer moves over the page, outside it
- **THEN** the popover goes

#### Scenario: Leaving with text typed
- **WHEN** the user has typed "wal" in the popover, and the pointer moves over the page
- **THEN** the popover stays, and goes when the user presses Esc or clicks the page

#### Scenario: Another folder
- **WHEN** the popover of "Docs" shows with nothing typed, and the pointer moves to the row of the closed folder "Trip" and rests there
- **THEN** the popover of "Docs" goes, and that of "Trip" shows

#### Scenario: Opening the folder
- **WHEN** the popover shows, and the user clicks the folder's row
- **THEN** the folder opens, and the popover goes

#### Scenario: The folder's menu
- **WHEN** the popover shows, and the user right-clicks the folder's row
- **THEN** the popover goes, and the folder's menu opens

#### Scenario: The page's field
- **WHEN** the caret is in a page's text field, the pointer rests on a closed folder's row and then leaves it, and the user types
- **THEN** the text goes to the page's field

## ADDED Requirements

### Requirement: The popover's motion
As it shows, the popover SHALL grow from three quarters of its size while it fades in, from its edge beside the sidebar level with the folder's row, over about 0.15 seconds, as in Arc. As it goes, it SHALL shrink back there while it fades out, over about 0.1 seconds, from wherever its growing in had got to. With Reduce Motion on, it SHALL show and go at once.

#### Scenario: Showing
- **WHEN** the pointer rests on the row of the closed folder "Docs"
- **THEN** the popover grows from the row and fades in

#### Scenario: Going
- **WHEN** the popover shows with nothing typed, and the pointer moves over the page
- **THEN** after the popover's wait it shrinks back toward the row and fades out

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the pointer rests on the row of "Docs"
- **THEN** the popover shows whole at once, with the keyboard in its field

### Requirement: The keyboard as the popover moves
The field SHALL take the keyboard once the popover has grown, and the keyboard SHALL go back once the popover has gone. A key pressed as it grows in SHALL go to the field, and one pressed as it shrinks away to where the keyboard goes back.

#### Scenario: Grown
- **WHEN** the popover of "Docs" has grown in
- **THEN** its field has the keyboard

#### Scenario: Typing as it grows in
- **WHEN** the popover of "Docs" is growing in, and the user types "pl"
- **THEN** the field reads "pl" and the popover lists the tabs that match it

#### Scenario: Typing as it shrinks away
- **WHEN** the caret was in a page's text field, the popover is shrinking away after Esc, and the user types "a"
- **THEN** the page's field gets the "a"

### Requirement: The popover's surface
The popover's surface SHALL let the page show through as little as Arc's: in Light Mode, over a blue page of (122, 185, 240), it SHALL measure about (231, 246, 251). A row's highlight SHALL be as far from the popover's sides as the first row's is from the line under the field and the last row's from the popover's bottom edge.

#### Scenario: Over a coloured page
- **WHEN** the popover shows in Light Mode over a page of the blue (122, 185, 240)
- **THEN** its surface away from the rows measures about (231, 246, 251)

#### Scenario: One tab
- **WHEN** the popover of a folder with one tab shows
- **THEN** the gap below its highlighted row equals the gap above it
