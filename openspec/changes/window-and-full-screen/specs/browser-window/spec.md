## RENAMED Requirements

- FROM: `### Requirement: Double tap to leave full screen`
- TO: `### Requirement: Esc twice to leave full screen`
- FROM: `### Requirement: The sidebar gives way in a narrow window`
- TO: `### Requirement: The sidebar keeps its width in a narrow window`

## ADDED Requirements

### Requirement: The card in macOS full screen
In macOS full screen, the page card SHALL keep its margins, corners and shadow beside the shown sidebar, and fill the screen, square and without a shadow, while the sidebar is hidden. A split's panes SHALL keep the gap between them.

#### Scenario: Hiding the sidebar
- **WHEN** the window is in macOS full screen and the user hides the sidebar
- **THEN** the card grows to the screen's edges as the sidebar slides out, with square corners and no shadow

#### Scenario: Revealing the sidebar
- **WHEN** the user then rests the pointer on the screen's leading edge
- **THEN** the sidebar shows over the card, which stays as it is

### Requirement: Window controls in full screen
In full screen, the window's or a page's, the window controls SHALL be in the title bar macOS reveals while the pointer is at the top of the screen, with the sidebar shown or hidden. Over a page in full screen that title bar SHALL be opaque, in the system's window colour; otherwise it SHALL be transparent. As the window leaves full screen with the sidebar hidden, they SHALL be hidden from the start.

#### Scenario: Window full screen with the sidebar hidden
- **WHEN** the window is in macOS full screen with the sidebar hidden and the user moves the pointer to the top of the screen
- **THEN** the title bar macOS reveals shows the window controls, over the top of the card

#### Scenario: Page full screen
- **WHEN** a video is in full screen and the user moves the pointer to the top of the screen
- **THEN** the title bar macOS reveals shows the window controls on an opaque bar, with none of the video behind them, and both go as the pointer leaves

#### Scenario: Leaving full screen
- **WHEN** the window leaves full screen with the sidebar hidden
- **THEN** no window controls show over the page, on the way or afterwards

## MODIFIED Requirements

### Requirement: Window size and placement restored
A window restored at launch SHALL have the size, position, minimized and full-screen state Chromium's session restore records, as Chromium's window would. With restoring windows off, the one window SHALL have those of the window that was last active. A window with nothing recorded to go by SHALL open 1400 points wide and 880 tall, in the middle of the screen's usable area, or smaller on a screen with less room, 22 points from its edges.

#### Scenario: Relaunch with two windows
- **WHEN** restoring windows is on, and Clair relaunches after two native windows were open at different sizes
- **THEN** both windows reopen at their previous sizes and positions with their tabs

#### Scenario: Relaunch into one window
- **WHEN** it is off, and Clair relaunches after two native windows were open at different sizes
- **THEN** one window opens, at the size and position of the one that was last active

#### Scenario: First launch
- **WHEN** a new profile opens its first window on a screen with 1920 by 1050 usable points
- **THEN** the window is 1400 by 880 points, with as much room to its left as to its right and as much above as below

#### Scenario: First launch on a small screen
- **WHEN** a new profile opens its first window on a screen with 1440 by 800 usable points
- **THEN** the window is 1396 by 756 points, 22 points from each edge

### Requirement: Esc twice to leave full screen
In the window's own full screen, an Esc that nothing uses SHALL show "[esc] again to exit fullscreen" in the popup, and another while the popup shows that SHALL leave full screen. The page SHALL receive an Esc first. An Esc that the page uses, as to close a dialog of its own, or that Clair's interface does, as to close the command bar, find or a sheet, SHALL do only that and SHALL NOT count. Holding Esc SHALL NOT leave full screen.

#### Scenario: One press
- **WHEN** the window is in full screen with the focus on the page and the user presses Esc once
- **THEN** the page receives the Esc, the popup reads "[esc] again to exit fullscreen", and the window stays in full screen

#### Scenario: A second press
- **WHEN** the window is in full screen, with the focus on the page or in the sidebar, and the user presses Esc, then again 3 seconds later
- **THEN** the window leaves full screen

#### Scenario: A press after the notice has gone
- **WHEN** the user presses Esc, and again once the popup has hidden or shows something else, such as "Copied Current URL"
- **THEN** the window stays in full screen, and the popup again reads "[esc] again to exit fullscreen"

#### Scenario: The page uses the key
- **WHEN** a page cancels the Esc's `keydown`, or closes a dialog of its own with it, and the user presses Esc twice
- **THEN** the page gets both, the window stays in full screen, and the popup doesn't read "[esc] again to exit fullscreen"

#### Scenario: Esc closes the command bar
- **WHEN** the window is in full screen with the command bar open and the user presses Esc
- **THEN** the command bar closes, the window stays in full screen, and the popup doesn't show "[esc] again to exit fullscreen"

### Requirement: Dragging the window from the top of the page
While the preference is on, a drag that starts on the page within 60 points of its card's top SHALL move the window, unless the page keeps it. What lies above the page in the card, such as the toolbar, SHALL count towards the 60 points. In a split, each pane's page SHALL have the strip. The strip SHALL span the page's width, however far the page is scrolled and whatever its content. A drag that starts anywhere else on the page SHALL reach the page as before.

#### Scenario: Drag from empty space at the top of the page
- **WHEN** the user presses on empty space 20 points below the page's top edge and drags 40 points down and to the right
- **THEN** the window moves with the pointer, and the page's content doesn't scroll, select or change

#### Scenario: Sidebar hidden
- **WHEN** the sidebar is hidden and the user drags from empty space 20 points below the page's top edge
- **THEN** the window moves with the pointer

#### Scenario: Edge of the strip
- **WHEN** no toolbar shows and the user drags from empty space 58 points below the page's top edge, and then from 61 points below it
- **THEN** the first drag moves the window, and the second reaches the page and leaves the window in place

#### Scenario: Under the toolbar
- **WHEN** the toolbar shows, 32 points tall, and the user drags from empty space 26 points below the page's top edge, and then from 30 points below it
- **THEN** the first drag moves the window, and the second reaches the page and leaves the window in place

#### Scenario: The trailing pane
- **WHEN** the page is split and the user drags from empty space 20 points below the top edge of the trailing pane's page
- **THEN** the window moves with the pointer

#### Scenario: Tall page header
- **WHEN** the page has a 120-pixel header and the user drags from empty space in it 80 points below the page's top edge
- **THEN** the drag reaches the page and the window stays in place

#### Scenario: Drag from below into the strip
- **WHEN** the user presses on empty space 100 points below the page's top edge and drags up into the strip
- **THEN** the drag reaches the page and the window stays in place

#### Scenario: Scrolled page
- **WHEN** the page is scrolled down and the user drags from empty space 20 points below the page's top edge
- **THEN** the window moves with the pointer

#### Scenario: Inactive window
- **WHEN** another app is active and the user drags from the strip at the top of a Clair window's page, over empty space, text or a link
- **THEN** Clair becomes active, and the window comes forward and moves with the pointer

### Requirement: Window controls follow the sidebar
The window controls SHALL move with the sidebar: they SHALL slide with it while it hides, shows or is revealed over the page, sit at the same place relative to the revealed sidebar's corner, and be hidden while the sidebar is hidden and not revealed ("Window controls in full screen" has the exception). Where the system can't move them while the sidebar moves, they SHALL instead be hidden during the motion and shown at their place once it ends, and Clair SHALL log that once per launch.

#### Scenario: Hiding the sidebar
- **WHEN** the user presses Cmd+S with the sidebar shown
- **THEN** the window controls slide out with the sidebar and are hidden once it is hidden

#### Scenario: Revealed sidebar
- **WHEN** the sidebar is hidden and the pointer rests on the window's leading edge
- **THEN** the window controls slide in with the revealed sidebar and sit at the same place relative to its top leading corner as in the shown sidebar

#### Scenario: System that can't move them during motion
- **WHEN** the sidebar hides, shows or is revealed on a macOS where the window controls can't follow it
- **THEN** the window controls are hidden while it moves, appear at their place once it stops, and Clair's log says once that they can't follow the sidebar on this macOS

### Requirement: The sidebar keeps its width in a narrow window
The docked sidebar SHALL keep its chosen width as the window narrows, down to the window's smallest size, 500 by 300 points: only the page SHALL shrink. A sidebar the smallest window has no room for beside the card's margins, one wider than 480 points, SHALL give up the rest and return to the chosen width as the window widens, and the chosen width SHALL stay the one new windows open with.

#### Scenario: Narrowing the window
- **WHEN** the sidebar is 400 points wide and the user drags the window down to its smallest size
- **THEN** the sidebar stays 400 points wide, and the page's card is 90 points wide

#### Scenario: Widest sidebar in the smallest window
- **WHEN** the sidebar is at its widest, 500 points, and the user drags the window down to its smallest size
- **THEN** the sidebar is 480 points wide, and the card's margins stay

#### Scenario: Widening again
- **WHEN** the user then widens that window until the sidebar's chosen width fits beside the page
- **THEN** the sidebar is back at its widest, and widening further widens only the page

#### Scenario: New window
- **WHEN** a small window had no room for all of the sidebar's width and the user opens a new window wide enough for it
- **THEN** the new window's sidebar has the chosen width, not the narrowed one

#### Scenario: Dragging the edge in a small window
- **WHEN** the user drags the sidebar's edge outwards in a window at its smallest size
- **THEN** the sidebar stops widening at 480 points
