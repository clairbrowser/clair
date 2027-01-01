## MODIFIED Requirements

### Requirement: When the downloads list opens and closes
The downloads list SHALL open once the pointer has rested on the downloads button for 0.125 seconds, or at once while the button shows progress or marks a download. It SHALL close 0.07 seconds after the pointer leaves the button and the list, or 0.5 seconds while the pointer is in the rest of the footer. With nothing to list, it SHALL open with a message. VoiceOver SHALL offer an action on the button that opens and closes the list.

#### Scenario: Pointer rests on the button
- **WHEN** a file was downloaded and the pointer rests on the downloads button
- **THEN** the list shows the file, and the button stops marking unseen downloads

#### Scenario: From the button to the list
- **WHEN** the list is open and the pointer moves from the button up to a row
- **THEN** the list stays open, until the pointer leaves it for the page or the tabs

#### Scenario: No downloads yet
- **WHEN** nothing has been downloaded in this session, in any window, and the pointer rests on the downloads button
- **THEN** the list opens with "No recent downloads" just above the footer


### Requirement: A pressed switcher item
While a switcher item is pressed, all of it SHALL shrink to 93 % of its size about its middle, over 0.15 seconds, eased out, showing its icon in full colour, and go back on release, or once the press leaves the item or becomes a drag. The press SHALL add no fill: an item in a whole strip SHALL keep the one it has under the pointer, and one in a compact strip SHALL show none. With Reduce Motion on, it SHALL change at once.

#### Scenario: Press
- **WHEN** the strip is whole and the user holds the mouse button down on another Space's item
- **THEN** the item's hover fill and its icon, in full colour, shrink together a little, without turning fainter

#### Scenario: Press in a compact strip
- **WHEN** the strip is compact and the user holds the mouse button down on an item
- **THEN** the item shrinks a little, with no fill behind it

#### Scenario: A drag
- **WHEN** the user then moves the pointer 4 points along the strip
- **THEN** the item goes back to its full size and follows the pointer

## ADDED Requirements

### Requirement: Downloads list with nothing to list
With no downloads from this session, or only finished ones whose files are gone, the downloads list SHALL show "No recent downloads" in place of its rows, where the lowest row would be. It SHALL open, close and clear what's behind it as it does with rows. An open list whose last download goes SHALL show the message and stay open.

#### Scenario: Every file gone
- **WHEN** the file of every download is in the Trash and the pointer rests on the downloads button
- **THEN** the list opens with "No recent downloads", and the button stops marking unseen downloads

#### Scenario: A download starts meanwhile
- **WHEN** the list says "No recent downloads" and a download starts
- **THEN** the download's row takes the message's place

#### Scenario: The last download goes
- **WHEN** the list shows one download and the user chooses Remove from List in its menu
- **THEN** the list says "No recent downloads" until the pointer leaves it

### Requirement: Room above the downloads list
While the downloads list is open, the 24 points above its top row SHALL count as the list for when it closes. A click there SHALL go to what's under it.

#### Scenario: Just past the top row
- **WHEN** the list is open and the pointer rests 20 points above its top row
- **THEN** the list stays open, and it closes once the pointer goes 30 points above the row
