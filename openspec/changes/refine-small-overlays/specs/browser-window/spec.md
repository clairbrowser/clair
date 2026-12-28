# browser-window

## RENAMED Requirements

- FROM: `### Requirement: Toasts`
- TO: `### Requirement: Short confirmations`

## ADDED Requirements

### Requirement: Sending a notice away
A swipe with two fingers on a trackpad, or a drag, of 16 points on the popup, towards the window's edge beside it or up, SHALL send the popup away. The page below SHALL NOT scroll with the swipe.

#### Scenario: Swiping a notice away
- **WHEN** a notice shows and the user swipes right with two fingers on it
- **THEN** it leaves at once, and the page doesn't scroll

#### Scenario: Dragging a notice away
- **WHEN** a notice shows and the user drags it up
- **THEN** it leaves at once

### Requirement: A notice that waits
While the pointer is over a notice with a button, the notice SHALL stay, and SHALL have its full time again once the pointer leaves. A notice that asks for an answer (`protected-media`) SHALL stay until it's answered or closed with its close button.

#### Scenario: The pointer on a notice with a button
- **WHEN** "Copied Current URL" shows and the user rests the pointer on it for 10 seconds, then moves it off
- **THEN** the notice stays all that time, and hides about 5 seconds after the pointer left

#### Scenario: The pointer on a notice without a button
- **WHEN** the popup shows the zoom level and the pointer rests on it
- **THEN** it hides after about 5 seconds

### Requirement: The popup's motion
The popup SHALL spring in from its top centre, from 40% of its size and with no fade, and leave by shrinking back there as it fades, in under a tenth of a second. A notice that replaces the one showing SHALL make the popup swell a little and settle. With Reduce Motion on, the popup SHALL only fade in and out, and SHALL NOT move for a new notice.

#### Scenario: A second message
- **WHEN** the popup shows "110%" and the user zooms in again
- **THEN** it reads "125%" and swells a little, in its place

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user presses Shift+Cmd+C
- **THEN** the popup fades in at its full size, and later fades out

### Requirement: The link status's words are dimmer than the address
While a modifier key puts words around the address in the link status (`split-view`, `peek`), the words SHALL be dimmer than the address.

#### Scenario: Holding Option
- **WHEN** the link status shows and the user holds Option
- **THEN** "Open" and "in Split View" are grey around the address

### Requirement: A long address in the link status
The link status SHALL be at most 528 points wide, with a longer address cut in its middle, until the pointer has been on the link for a second. It SHALL then grow at once to show the whole address, up to the width of the page less 12 points. Another link SHALL start over.

#### Scenario: Resting on a long link
- **WHEN** the pointer rests on a link whose address is wider than 528 points, in a wide window
- **THEN** the capsule shows it cut in its middle, and a second after the pointer came to the link shows it whole

#### Scenario: Another long link
- **WHEN** a link's address shows whole and the pointer moves to another long link
- **THEN** the other address shows cut in its middle for a second

## MODIFIED Requirements

### Requirement: Notice popup
Every notice in the popup at the card's top-trailing corner, Copy URL's and those below, SHALL show for the same time, about 5 seconds, and then hide by itself, unless it waits (`A notice that waits`). A new notice SHALL replace the one showing and show for the full time. A notice SHALL hide sooner only when a newer notice replaces it, when the user sends it away, or when what it describes ends, such as the full screen or the pointer lock it explains; that end SHALL hide only its own notice.

#### Scenario: One time for every notice
- **WHEN** the popup shows the full-screen notice, and later the zoom level
- **THEN** each stays for about 5 seconds

#### Scenario: A newer notice
- **WHEN** a notice has shown for 3 seconds and another one comes
- **THEN** the new one replaces it and stays for about 5 seconds

#### Scenario: Ending early
- **WHEN** the user leaves page full screen while its notice shows
- **THEN** the notice hides at once

#### Scenario: Ending after a newer notice
- **WHEN** the zoom level has replaced the full-screen notice and the user then leaves page full screen
- **THEN** the zoom level stays for the rest of its time

### Requirement: Zoom notice
When the user changes a page's zoom, by View's zoom commands, their shortcuts or a pinch, the popup SHALL show the new level alone, such as "110%". Each further change SHALL show its level in the same popup.

#### Scenario: Zooming in
- **WHEN** a page is at 100% and the user presses Cmd+=
- **THEN** the popup in the card's top-trailing corner reads "110%"

#### Scenario: Zooming again
- **WHEN** the zoom popup shows "110%" and the user presses Cmd+= again
- **THEN** the same popup reads "125%"

### Requirement: Find in page
Cmd+F SHALL open a floating find field at the top-trailing corner of the card. It SHALL highlight matches as the user types, show the active match's position and the total, step through matches with Return, Shift+Return, Cmd+G and Shift+Cmd+G, and with ↓ and ↑ in the field, and close with Esc. ↓ and ↑ SHALL leave the insertion point where it is. Pressing Cmd+F while the field is open SHALL put the keyboard in the field and select its text, wherever the keyboard was.

#### Scenario: Finding text
- **WHEN** the user presses Cmd+F on a page containing "clair" three times and types "clair"
- **THEN** the field shows "1 of 3", the first match is selected, and Cmd+G moves to "2 of 3"

#### Scenario: Stepping with the arrow keys
- **WHEN** the field holds "clair" with its insertion point in the middle and shows "1 of 3", and the user presses ↓, then ↑
- **THEN** the field shows "2 of 3", then "1 of 3", and the insertion point stays

#### Scenario: Closing find
- **WHEN** the user presses Esc in the find field
- **THEN** the field closes, the highlights are cleared, and focus returns to the page

#### Scenario: Cmd+F with the field open
- **WHEN** the find field is open holding "clair", the user clicks in the page and presses Cmd+F
- **THEN** the keyboard is in the find field with "clair" selected, and typing replaces it

### Requirement: Short confirmations
Short confirmations, "Copied Link", "Copied Links", "Cannot Add New Pane" and those Chromium shows as toasts, SHALL show in the notice popup, as its other notices do and one at a time with them, in a small capsule of the window's colour rather than the notices' tinted card.

#### Scenario: Copying a tab's link
- **WHEN** the user chooses Copy Link on a row
- **THEN** a "Copied Link" capsule springs in at the card's top-trailing corner and leaves after about 5 seconds

#### Scenario: A confirmation while a notice shows
- **WHEN** "Copied Current URL" shows and the user chooses Copy Link on a row
- **THEN** "Copied Link" takes its place
