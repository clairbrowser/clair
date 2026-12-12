# Spec Delta

## ADDED Requirements

### Requirement: Window contents follow the window's size
At every size the window can take, from its minimum up, the sidebar, the page and each control SHALL be laid out whole: none cut off by the window's edge, none overlapping another except what a requirement shows over the page (a revealed sidebar, a Peek, the command bar, find, a notice), and text cut short only with an ellipsis. While the window is resized, its contents SHALL follow in step, the page taking the change.

#### Scenario: Smallest window
- **WHEN** the user drags a window with the sidebar at its default width and the toolbar shown down to its smallest size
- **THEN** the sidebar keeps its width, the page card keeps its margins, and no control overlaps another or leaves the window

#### Scenario: Widening the window
- **WHEN** the user drags the trailing edge outwards of a window whose sidebar is at its chosen width
- **THEN** the sidebar keeps its width, and the page card widens with the window as it moves

#### Scenario: Smallest window with a split
- **WHEN** the window shows a split and the user drags it down to its smallest size
- **THEN** both panes keep their ratio and their headers, each header leaves controls out as `page-toolbar` and `split-view` describe, with no button cut or overlapping, and neither pane overlaps the sidebar or the other pane

#### Scenario: Revealed sidebar
- **WHEN** the sidebar is hidden and revealed over the page in a window at its smallest size
- **THEN** the sidebar lies over the page as `sidebar` describes, and the page keeps its size under it

#### Scenario: A longer language
- **WHEN** Clair runs in a language whose text is longer than English and shows a label beside controls in the sidebar or a header
- **THEN** the label takes the room the controls leave and is cut short with an ellipsis, and no control is pushed out of its row

### Requirement: The sidebar gives way in a narrow window
While the window is too narrow for the docked sidebar at its chosen width beside a page about 210 points wide, the sidebar SHALL be narrower than chosen, by as much as the page needs and never below its own minimum. It SHALL return to the chosen width as the window widens, and the chosen width SHALL stay the one new windows open with. Dragging the sidebar's edge SHALL stop where the page would get narrower than that.

#### Scenario: Widest sidebar in the smallest window
- **WHEN** the sidebar is at its widest and the user drags the window down to its smallest size
- **THEN** the sidebar narrows as the window does, the page stays about 210 points wide with its card's margins, and the sidebar isn't narrower than its minimum

#### Scenario: Widening again
- **WHEN** the user then widens that window until the sidebar's chosen width fits beside the page
- **THEN** the sidebar is back at its widest, and widening further widens only the page

#### Scenario: New window
- **WHEN** the sidebar was narrowed by a small window and the user opens a new window wide enough for it
- **THEN** the new window's sidebar has the chosen width, not the narrowed one

#### Scenario: Dragging the edge in a small window
- **WHEN** the user drags the sidebar's edge outwards in a window at its smallest size
- **THEN** the sidebar stops widening once the page is about 210 points wide

### Requirement: Top row follows the window controls
The sidebar's top-row buttons SHALL be vertically centred on the window controls, and the first of them SHALL start after the zoom button, wherever the system draws the window controls and whatever their size and spacing. The sidebar SHALL NOT narrow so far that the compact top row reaches the zoom button. While the toolbar shows, the top row SHALL hold no buttons, only the window controls.

#### Scenario: Wherever the window controls are
- **WHEN** a native window opens with the sidebar shown and the toolbar off, wherever the system draws the window controls
- **THEN** the top-row buttons are centred on the window controls' centre line, and the hide-sidebar button starts after the zoom button, clear of it

#### Scenario: Narrowest sidebar
- **WHEN** the toolbar is off and the user drags the sidebar's edge as far left as it goes
- **THEN** the compact top row's back button starts after the zoom button

#### Scenario: Toolbar shown
- **WHEN** a native window opens with the sidebar and the toolbar shown
- **THEN** the sidebar's top row shows the window controls at their place and no buttons

## REMOVED Requirements

### Requirement: Top row laid out from the window controls
**Reason**: Replaced by "Top row follows the window controls", which keeps its text and merges its two scenarios about where the system draws the window controls into one, without the offsets measured on macOS 27.
**Migration**: None for users. Tests that read the measured offsets (24, 7 and 81 points) assert instead that the top row is centred on the window controls and starts after the zoom button.
