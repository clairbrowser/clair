## MODIFIED Requirements

### Requirement: The split button
The toolbar SHALL show a split button at its trailing end (`page-toolbar`), and a split's pane headers just before their close buttons (see "Pane headers"), as in Arc, with the tooltip "Split view". Its menu SHALL open below it on the press (`sidebar`, "A button while its menu or popover is open"). No split button SHALL show on a Peek's toolbar, nor while the toolbar preference is off and the page isn't split.

#### Scenario: The toolbar
- **WHEN** the toolbar shows a page that isn't split
- **THEN** the split button sits at its trailing end, with the site-controls button to its left

#### Scenario: Sidebar layout
- **WHEN** the toolbar preference is off, the page isn't split, and the pointer is over the URL field
- **THEN** no split button shows

#### Scenario: A Peek's toolbar
- **WHEN** a Peek is open with the toolbar shown
- **THEN** the Peek's toolbar shows no split button

### Requirement: Selecting the split row
Clicking anywhere on a split's row, named or not, SHALL show the split with the pane focused last focused, or open a pinned split that isn't open with its trailing pane focused. A chip SHALL NOT be selected on its own. A favorited split's tile and a split's row in a folder's popover (`tab-folders`) SHALL do the same.

#### Scenario: Clicking a chip
- **WHEN** a split of "News" and "Docs" was last focused on "Docs", another tab is shown, and the user clicks the "News" chip
- **THEN** the window shows the split with "Docs" focused

### Requirement: Pages of a pinned split
A pinned or favorited split SHALL keep a pinned URL for each page. Selecting it SHALL open each page that isn't open, as a split. Its row or tile SHALL show no "/" and offer no Back to Pinned URL; a double-click on a favorited split's tile goes back to it ("Clicking the favorite split tile").

#### Scenario: Navigated away
- **WHEN** the "Mail" pane of a pinned split follows a link to another page of its site
- **THEN** the row shows the new page's icon and title in its chip, with no "/", and Tabs › Back to Pinned URL is disabled

### Requirement: Dropping a tab on a tab's row
A Today tab, pinned tab or favorite dropped on the middle of another Today tab's row, once the drag has rested there ("Resting on a tab's row"), SHALL make a split of the two, shown in the window with the dropped tab focused. The dropped tab SHALL be the leading pane when the pointer is in the leading half of the sidebar, and the trailing pane otherwise. The split's row SHALL take the place of the row the tab was dropped on. A drop near the row's top or bottom edge SHALL reorder as before.

#### Scenario: On the trailing half
- **WHEN** the user drops the Today tab "Docs" on the middle of the row of the Today tab "News", in the trailing half of the sidebar
- **THEN** the window shows a split of "News" leading and "Docs" trailing and focused, and Today lists one split row for both, where "News" was

#### Scenario: On the leading half
- **WHEN** the user drops "Docs" on the middle of the row of "News", in the leading half of the sidebar
- **THEN** the window shows a split of "Docs" leading and focused and "News" trailing

#### Scenario: From above or below
- **WHEN** Today lists "Docs", "Blog" and "News", and the user drops "Docs" on the middle of the row of "News"
- **THEN** Today lists "Blog" and then the split, whichever of its tabs was opened first

#### Scenario: The row's edge
- **WHEN** the user drops "Docs" on the top edge of the row of "News"
- **THEN** "Docs" is listed just above "News", and no split is made

### Requirement: The named split's row
A named split SHALL show, in Today and in the pinned section, as one row in place of its chips: a badge with the number of its tabs where a tab's favicon is, and its name, as in Arc. Hovering a named Today split SHALL show one ×, "Close Split View", which closes both its tabs, selected or not; a pinned one SHALL show the − or × of "The pinned split row". Its menu SHALL be the split's ("The split row's menu").

#### Scenario: A named split
- **WHEN** a Space's Today tabs are "Mail" and a split of "News" and "Docs" named "Reading"
- **THEN** the sidebar lists "Mail" and one row with a badge reading "2" and "Reading"

#### Scenario: Closing it
- **WHEN** the user hovers that row and clicks its ×
- **THEN** "News" and "Docs" both close

### Requirement: Recording dot on a split
A split's row SHALL show the recording dot (`sidebar`, `Recording dot on a tab's row`) in the chip of each page that uses the camera or the microphone, as in Arc: at the chip's leading end, with its favicon and title 6 points after the dot, placed at once without sliding. The chip of a page that's shared SHALL show the ring of "Ring on a shared tab's row" (`sidebar`). A favorited split's tile SHALL show no dot or ring, as in Arc, and neither SHALL a named split's row.

#### Scenario: One pane in a call
- **WHEN** the trailing page of a split in Today uses the camera and the leading page doesn't
- **THEN** the row's trailing chip shows the dot left of its favicon, and the leading chip shows none

#### Scenario: One pane shared
- **WHEN** a call shares the leading page of a split
- **THEN** the row's leading chip has the yellow ring and no dot, and the trailing chip has neither

#### Scenario: A favorited split
- **WHEN** the leading page of a favorited split uses the microphone
- **THEN** its tile shows no dot

#### Scenario: A named split
- **WHEN** a page of the split named "Reading" uses the camera and the microphone
- **THEN** its row shows its badge and "Reading", and no dot

### Requirement: A page's submenu in the split's menu
The split's menu SHALL hold one submenu per page, in pane order, titled with the page's title or custom name, as its chip shows it. Each SHALL offer Copy Link, Duplicate, and Mute or Unmute, acting on that page as the same items of its tab's menu do. For a page of a pinned or favorited split that isn't open, Copy Link SHALL copy its pinned URL.

#### Scenario: Muting one page
- **WHEN** the user chooses "Docs" › Mute in the menu of a split of "News" and "Docs"
- **THEN** "Docs" is muted, and "News" isn't

#### Scenario: Duplicating one page
- **WHEN** the user chooses "Docs" › Duplicate
- **THEN** a copy of "Docs" opens as a Today tab of its own, and the split keeps its two pages

### Requirement: Clicking the favorite split tile
A click on either half of a favorited split's tile SHALL show the split as a click on a split's row does ("Selecting the split row"). A double-click SHALL also take the page of the half clicked back to its pinned URL when it's away from it, and leave the other page as it is.

#### Scenario: Either half
- **WHEN** a favorited split of "Verge" and "Ars" was last focused on "Ars", another tab is shown, and the user clicks the leading half of its tile, "Verge"'s
- **THEN** the split shows with "Ars" focused

#### Scenario: Double-clicking a half
- **WHEN** both pages have followed a link to another page of their site and the user double-clicks the leading half
- **THEN** "Verge" loads its pinned URL, "Ars" keeps its page, and the focus is where it was last
