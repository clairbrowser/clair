# Spec Delta

## ADDED Requirements

### Requirement: Window contents follow the window's size
At every size the window can take, from its minimum up, and in every state it can show, the sidebar, the page and each control in the window SHALL be laid out whole: none overlapping another, none cut off by the window's edge, and text cut short only with an ellipsis. While the window is resized, its contents SHALL follow in step, and the sidebar SHALL keep its width while the page takes the change.

#### Scenario: Smallest window
- **WHEN** the user drags a window with the sidebar and the toolbar shown down to its smallest size
- **THEN** the sidebar keeps its width, the page card keeps its margins, and no control overlaps another or leaves the window

#### Scenario: Widening the window
- **WHEN** the user drags the window's trailing edge outwards
- **THEN** the sidebar keeps its width, and the page card widens with the window as it moves

#### Scenario: Smallest window with a split
- **WHEN** the window shows a split and the user drags it down to its smallest size
- **THEN** both panes keep their ratio and their headers, each header leaves controls out as `page-toolbar` describes, and neither pane overlaps the sidebar or the other pane

#### Scenario: A longer language
- **WHEN** Clair runs in a language whose text is longer than English and shows a label beside controls in the sidebar or a header
- **THEN** the label takes the room the controls leave and is cut short with an ellipsis, and no control is pushed out of its row

## MODIFIED Requirements

### Requirement: Top row laid out from the window controls
The sidebar's top-row buttons SHALL be vertically centred on the window controls, and the first of them SHALL start after the zoom button, wherever the system draws the window controls and whatever their size and spacing. The sidebar SHALL NOT narrow so far that the compact top row reaches the zoom button. While the toolbar shows, the top row SHALL hold no buttons, only the window controls.

#### Scenario: Default top row on macOS 27
- **WHEN** a native window opens with the sidebar shown and the toolbar off on macOS 27
- **THEN** the top-row buttons are centred on the window controls' centre line, and the hide-sidebar button starts after the zoom button, clear of it

#### Scenario: Window controls drawn elsewhere
- **WHEN** the toolbar is off and the system draws the window controls a few points higher or lower, or wider apart, than on macOS 27
- **THEN** the top-row buttons move to stay centred on them, and the hide-sidebar button still starts after the zoom button

#### Scenario: Narrowest sidebar
- **WHEN** the toolbar is off and the user drags the sidebar's edge as far left as it goes
- **THEN** the compact top row's back button starts after the zoom button

#### Scenario: Toolbar shown
- **WHEN** a native window opens with the sidebar and the toolbar shown
- **THEN** the sidebar's top row shows the window controls at their place and no buttons
