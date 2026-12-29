## ADDED Requirements

### Requirement: A folder's row let go in its own place
A folder's row dragged by itself and dropped where it stays where it was SHALL open or close the folder, as its click does ("A row let go in its own place"), and end a selection. All of its own row SHALL be such a place, but not the rows it lists. A drag of it that ends any other way SHALL leave it open or closed as it was.

#### Scenario: A click that strays
- **WHEN** the user presses the row of the open folder "Work", moves the pointer 6 pt and releases it, still over that row
- **THEN** "Work" closes, in the place it had

#### Scenario: In itself
- **WHEN** the user drags the row of the open folder "Work" and lets go of it over the second tab it lists
- **THEN** the row goes back, and "Work" is still open

#### Scenario: Cancelled
- **WHEN** the user drags the row of "Work" and presses Esc
- **THEN** the row goes back, and "Work" is still open
## MODIFIED Requirements

### Requirement: A menu item's favicon
A page's favicon in the back and forward buttons' menus, in Split with Tab's lists, in a split's menu and in the menu bar's Bookmarks and History menus SHALL have the rounded corners of "A row's favicon". One that is only a black or a white shape SHALL be drawn in the colour of its item's text, a highlighted item's included, and SHALL follow the menu's appearance.

#### Scenario: A black glyph in Dark Mode
- **WHEN** the Mac is in Dark Mode and a menu lists a page whose favicon is a black shape on nothing
- **THEN** the item shows the shape in white, as its title

#### Scenario: A white glyph in Light Mode
- **WHEN** the Mac is in Light Mode, a menu lists a page whose favicon is a white shape on nothing, and the pointer comes over its item
- **THEN** the shape is dark, as the title, and turns white with it as the item is highlighted

#### Scenario: A bookmark
- **WHEN** the Mac is in Dark Mode and the user opens the Bookmarks menu, which lists a page whose favicon is a black shape on nothing
- **THEN** the shape is white, as the bookmark's title
